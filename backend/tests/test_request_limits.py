import asyncio
import unittest

from backend.app.request_limits import RequestBodyLimitMiddleware


class RequestBodyLimitTests(unittest.TestCase):
    def run_asgi(self, body_chunks, content_length=None, limit=8):
        app_called = False
        sent = []
        chunks = iter(body_chunks)
        remaining = len(body_chunks)

        async def receive():
            nonlocal remaining
            try:
                body = next(chunks)
            except StopIteration:
                return {"type": "http.request", "body": b"", "more_body": False}
            remaining -= 1
            return {
                "type": "http.request",
                "body": body,
                "more_body": remaining > 0,
            }

        async def app(scope, app_receive, send):
            nonlocal app_called
            app_called = True
            request = await app_receive()
            sent.append({"type": "app.body", "body": request["body"]})

        async def send(message):
            sent.append(message)

        headers = []
        if content_length is not None:
            headers.append((b"content-length", str(content_length).encode("ascii")))
        scope = {"type": "http", "headers": headers}
        asyncio.run(RequestBodyLimitMiddleware(app, max_body_bytes=limit)(scope, receive, send))
        return app_called, sent

    def test_accepts_body_at_limit_and_forwards_it(self):
        called, sent = self.run_asgi([b"1234", b"5678"], content_length=8)
        self.assertTrue(called)
        self.assertEqual(sent, [{"type": "app.body", "body": b"12345678"}])

    def test_rejects_oversized_content_length_without_calling_app(self):
        called, sent = self.run_asgi([b""], content_length=9)
        self.assertFalse(called)
        self.assertEqual(sent[0]["status"], 413)

    def test_rejects_oversized_stream_without_content_length(self):
        called, sent = self.run_asgi([b"1234", b"56789"])
        self.assertFalse(called)
        self.assertEqual(sent[0]["status"], 413)


if __name__ == "__main__":
    unittest.main()
