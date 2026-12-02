# Real-Money Economy Risk Assessment

## Recommendation

Keep the Elyndor Heartlands slice virtual-currency-only. Its gold, items, quest rewards, and progression are in-game systems; do not sell currency or items for cash, enable cash-out, or imply that virtual assets have monetary value. An Entropia-style real-money economy would be a separate product and regulatory commitment, not an incremental quest or shop feature. This note is design guidance, not legal, tax, or financial advice.

## Risks to resolve before reconsidering

- **Regulatory and payments:** Selling or redeeming virtual value can trigger jurisdiction-specific rules for stored value, money transmission, gambling, consumer protection, sanctions, privacy, tax, and refunds. Payment processors may prohibit or restrict these models. Cash-out adds identity checks, eligibility and age limits, reporting, disputes, and ongoing compliance obligations.
- **Fraud and integrity:** Expect stolen payment methods, chargebacks, account takeover, laundering attempts, collusion, bot farming, and marketplace manipulation. Duplication, rollback, replay, and race-condition bugs can create redeemable value or make payments and withdrawals exceed legitimate balances.
- **Economy balance:** Cash-linked drops and prices can turn ordinary balance changes into financial losses. Inflation, scarcity, pay-to-win pressure, speculative trading, and loss of earned value can damage both play and trust. Player-to-player transfers and secondary markets amplify these effects.
- **Audit and security:** Monetary balances require authoritative, append-only transaction records, idempotent settlement, reconciliation, access controls, key management, monitoring, incident response, and independently reviewable audit trails. Client-side state or ordinary save files cannot be trusted as a ledger.

## Minimum prerequisites

Before any live-money proposal, require a written product and threat model; jurisdiction-by-jurisdiction legal, tax, privacy, and payments review; processor approval; a compliant identity and age-verification plan where required; and documented refund, dispute, sanctions, and customer-support operations. Design a server-authoritative ledger with immutable double-entry transactions, idempotency, reconciliation, and tested recovery; commission independent security and abuse reviews; establish fraud monitoring, rate limits, bot response, and incident procedures; and model economy stability, player protection, and clear disclosures. Launch only after these controls, staffing, and ongoing compliance costs are funded and approved.

Until every prerequisite is met, keep currency non-purchasable and non-redeemable, and keep player assets without real-world cash value.
