# StoryDB - static campaign data for "The Unwritten".
#
# The campaign is deliberately additive: every chapter is gated by quests that
# already existed (or by the small set of story quests added alongside this
# file), so existing saves keep working and the sandbox remains playable.
# ChronicleSystem owns all mutable state; this file only holds authored content.
class_name StoryDB
extends RefCounted

const TITLE := "The Unwritten"
const SUBTITLE := "A tale of Eternal Realms"
const PROLOGUE_ZONE := "Barley Field"

# Chapters are ordered. A chapter unlocks when every quest id in "requires"
# is done. The prologue always unlocks on a new game.
const CHAPTERS: Array = [
	{
		"id": "prologue",
		"number": 0,
		"eyebrow": "PROLOGUE",
		"title": "The Ledger of Everything",
		"requires": [],
		"summary": "Every child in Elyndor learns the saying before they learn to read: the world remembers.",
		"lines": [
			"Every child in Elyndor learns the saying before they learn to read: the world remembers. The old stones remember the hands that stacked them. The river remembers every course it has cut.",
			"The scholars of the Arcane Spire call it the Chronicle: a ledger written into the land itself, in which every life, every deed, and every death leaves a mark that does not fade.",
			"For three hundred years, no new name had been added. The Chronicle was full, the world was settled, and the old saying had curdled into something closer to a warning.",
			"Then, on a cold, bright morning in the barley east of Elyndor, someone woke with no past at all."
		],
		"whisper": "No ink on you at all. Not a line. That is either the best thing to happen to this village in my lifetime, or the worst."
	},
	{
		"id": "ch1",
		"number": 1,
		"eyebrow": "CHAPTER ONE",
		"title": "The Stranger in the Barley",
		"requires": ["q_arrival"],
		"summary": "Old Man Thoren found you first. Elyndor has decided to feed you, employ you, and see what you become.",
		"lines": [
			"Old Man Thoren found you first, because Old Man Thoren found everything first. He leaned on his stick at the edge of the field and walked a slow circle around you, the way a man circles a horse he has not decided to buy.",
			"Within the hour you had been fed bread in the plaza, stared at by every chicken in Elyndor, and handed a job by Elara, who kept the herb garden by the well and did not believe in idle guests.",
			"By evening the third slime was a puddle, and something small and warm had settled behind your ribs, like a coal that had just caught.",
			"That is the world taking notes, Thoren said. Swing a blade and you grow a little more a swordsman. Chop a tree and you grow a little more a woodsman. Everyone here is allowed to change. You are too."
		],
		"whisper": "Think very carefully about what you practice. You will become it."
	},
	{
		"id": "ch2",
		"number": 2,
		"eyebrow": "CHAPTER TWO",
		"title": "The Grid",
		"requires": ["q_blade"],
		"summary": "Gorrim the Smith has not forged above the common grade in thirty years, and he is proud of it.",
		"lines": [
			"Everything that is made gets weighed, Gorrim said, feeding the forge with the grudging air of a man teaching a rival's child. Normal, Fine, Rare, Unique, Epic, Legendary. The Grid, the old smiths called it.",
			"It is not the metal that gets graded. It is you. Your hands, your patience, how many times you have failed at exactly this.",
			"Your first blade cracked in the quench. The second came out lopsided and humming with wrongness. The fifth would cut bread and, with luck, an enemy.",
			"Rough, Gorrim said. But yours. And then, almost too quietly to hear: every great smith started exactly here."
		],
		"whisper": "The Grid rewards obsession. Obsession is a very good way of vanishing from your own life. Stay in the room where people are."
	},
	{
		"id": "ch3",
		"number": 3,
		"eyebrow": "CHAPTER THREE",
		"title": "What the World Remembers",
		"requires": ["q_warlord"],
		"summary": "The King Slime fell. The Alpha's packs scattered. The Old Road emptied. Everything you do lands somewhere.",
		"lines": [
			"The King Slime rose out of the eastern flats in the second week of harvest, a mountain of green jelly bigger than a cottage. You went out and ended it with a rough sword and a good eye.",
			"But the Chronicle does not forget, and neither, you began to realise, does the land.",
			"When the Alpha Wolf fell, the packs scattered, and for three nights the village heard them move through the dark, restless, looking for a new order. When the Bandit Warlord fell, the road did not become safe. It became empty.",
			"Everything you do lands somewhere, Thoren said. You cut the head off a thing and the body goes looking for another. That is not a reason to stop. It is a reason to pay attention."
		],
		"whisper": "One autumn evening a delegation from the Azure Sword Hall appeared in the plaza. A week later a woman in crimson arrived on the Old Road. They agreed on this: they would not wait to learn what you are."
	},
	{
		"id": "ch4",
		"number": 4,
		"eyebrow": "CHAPTER FOUR",
		"title": "The Spire's Invitation",
		"requires": ["q_spire"],
		"summary": "At the heart of the Spire hangs a sheet of silver glass, and near the bottom is a single new line: Unwritten.",
		"lines": [
			"The old mountain road ran west through the Ironback foothills, then out across the narrow Frostveil causeway. Far out in the snow, something enormous with pale fur and eyes like cold lanterns watched you cross and, for reasons of its own, let you go.",
			"The Arcane Spire stood at the end of the world's patience. Its doors were open. Archmage Lira waited on the steps with her arms crossed, looking at you the way one looks at a book one has been told is dangerous.",
			"At the heart of the Spire hung a sheet of silver glass the height of three men, and written across it in faint, shifting script was the Chronicle itself. Near the bottom, in a hand so new the ink still glistened, was a single line.",
			"Unwritten. Barley field, east of Elyndor. Chose to swing the axe."
		],
		"whisper": "You are not just in the Chronicle. You are writing it. Which would be wonderful, if the margins were not being eaten."
	},
	{
		"id": "ch5",
		"number": 5,
		"eyebrow": "CHAPTER FIVE",
		"title": "The Tide Below",
		"requires": ["q_ledger_fading", "q_tide_below"],
		"summary": "The tide rose without rain. The serpent was not the cause. It was the plug in the dam.",
		"lines": [
			"The water at Mirror Pond had climbed over the flat stones where children skipped pebbles and was creeping into the lower fields. Fisherfolk spoke in low voices of something enormous circling below the surface.",
			"The Tide Serpent rose from the pond at dusk, a coil of blue-black scale and drowned light, big enough to wrap the whole old mill. The fight lasted until the stars were out.",
			"It was not until the last blow that you saw its eyes. They were not the eyes of a hunter. They were the eyes of something that had been guarding a door for a very long time and had forgotten why.",
			"It looked at you with something very like recognition, and spoke a single word in a voice that rang through the water and the bones of the world: Descend."
		],
		"whisper": "It was not the cause. It was the plug in the dam. So what pulled the plug out?"
	},
	{
		"id": "ch6",
		"number": 6,
		"eyebrow": "CHAPTER SIX",
		"title": "The Descent",
		"requires": ["q_heart_of_depths", "q_archive_seals"],
		"summary": "Below, the dungeon descends in floors, each one a culture that once believed it would last forever. On the deepest floor lies the Archive.",
		"lines": [
			"The way down had been sealed since before the village had a name. Gorrim and Borin broke it open with sledges while Thoren supervised from a folding chair. Elara packed healing potions.",
			"Below, the dungeon descended in floors, each one a culture that once believed it would last forever: a kingdom of drowned banners, a labyrinth of patient stone, a hundred halls of merchants and soldiers and scholars.",
			"On the deepest floor, past the last stronghold, lay the Archive. Its streets were lined with great grey seals, and every seal asked a question.",
			"At the end of the Archive, in a hall of silver glass that mirrored the Spire's own, stood a figure made entirely of absence."
		],
		"whisper": "The Archive is open. Answer the seals truthfully, from what the Chronicle recorded. Then face what waits at the end of the hall."
	},
	{
		"id": "epilogue",
		"number": 7,
		"eyebrow": "EPILOGUE",
		"title": "The Second Line",
		"requires": ["q_margin"],
		"summary": "The Ledger-glass wrote a new line the morning after you climbed out of the dark. It was not about you.",
		"lines": [
			"The Spire's Ledger-glass wrote a new line the morning after you climbed out of the dark. It was not about you. It read, in the same fresh, glistening ink: Unwritten. Meadow, near the Whispering Woods.",
			"Then another, a week later. Then three more.",
			"They came out of the barley, out of the riverbanks, out of the cold sand of the Cinderwake shores: strangers with bright eyes and no past, and Elyndor, which had learned a thing or two about welcoming them, set a place in the plaza for each.",
			"Gorrim took on three apprentices. Elara's herb garden doubled in size. The Azure Sword Hall and the Crimson Phoenix Pavilion began, with the tight reluctance of old rivals, to talk.",
			"And in the deepest part of the world, in a hall of silver glass that had been silent for three hundred years, the Archive began, very slowly, to write itself clean again."
		],
		"whisper": "The world remembers. The old saying had been a warning once. It is a promise now."
	}
]

# One beat per completed story quest. "consequence" is appended to the
# Chronicle's world-memory log and shown in the Chronicle tab.
const QUEST_BEATS: Dictionary = {
	"q_arrival": {
		"title": "A place at the table",
		"lines": ["Elara fed you, armed you, and put you to work. The village had decided you were worth feeding."],
		"consequence": "Elyndor set a place for a stranger with no past."
	},
	"q_slimes": {
		"title": "The first swing",
		"lines": ["You lost to the first slime and nearly lost to the second. By evening the third was a puddle, and something warm had caught behind your ribs."],
		"consequence": "The barley fields were cleared, and the village children learned your first title."
	},
	"q_ore": {
		"title": "Rust-streaked rock",
		"lines": ["Gorrim sent you into the hills for iron, and you came back with an eye for ore."],
		"consequence": "Gorrim's forge had stock again."
	},
	"q_blade": {
		"title": "The Grid tilts",
		"lines": ["Your first blade cracked in the quench. Your fifth was rough, but yours. The world had been taking notes."],
		"consequence": "A Normal-grade sword entered the Chronicle, and Gorrim's old lesson found a new student."
	},
	"q_herbs": {
		"title": "Bitter red remedy",
		"lines": ["Moonpetal and slime gel made a potion that smelled terrible and mended almost anything."],
		"consequence": "Elara's field stores grew by two careful bottles."
	},
	"q_king_slime": {
		"title": "The Gelatin King",
		"lines": ["The King Slime rose out of the eastern flats with a dozen fence posts turning slowly inside it. You ended it in front of the whole village."],
		"consequence": "The cheering was loud enough to wake the chickens, and the eastern flats were quiet again."
	},
	"q_alpha_wolf": {
		"title": "A reign ended",
		"lines": ["The Alpha Wolf had ruled the woods beyond Elyndor for longer than anyone alive. When it fell, the packs scattered."],
		"consequence": "For three nights the village heard wolves moving through the dark, restless, looking for a new order."
	},
	"q_warlord": {
		"title": "The empty road",
		"lines": ["The Bandit Warlord of the Old Road fell. The road did not become safe. It became empty."],
		"consequence": "Smaller crews moved into the vacuum. Prices at Mira's market crept up. A caravan arrived late and short."
	},
	"q_spire": {
		"title": "The first new entry",
		"lines": ["At the heart of the Spire, the silver glass held one line in fresh ink: Unwritten. Barley field, east of Elyndor. Chose to swing the axe."],
		"consequence": "Archmage Lira opened the Spire's door, and warned that it would be difficult to leave."
	},
	"q_ledger_fading": {
		"title": "The margins being eaten",
		"lines": ["Lira showed you the edges of the Ledger-glass, where old entries had begun to blur and fade, names thinning into pale smudges."],
		"consequence": "The world is forgetting, Lira said. Something is unwriting it from below."
	},
	"q_tide_below": {
		"title": "Descend",
		"lines": ["The Tide Serpent's eyes cleared for a breath, like fog parting. It looked at you with recognition and spoke one word: Descend."],
		"consequence": "The tide began, slowly, to fall. A Heart of Depths glowed in the silt where the serpent had lain."
	},
	"q_heart_of_depths": {
		"title": "The plug in the dam",
		"lines": ["Lira turned the cold stone over in her hands. It was not a weapon. It was a key, and something had pulled it free."],
		"consequence": "The way down was opened. Gorrim and Borin broke the seal with sledges while Thoren supervised from a folding chair."
	},
	"q_two_invitations": {
		"title": "Two invitations",
		"lines": ["The Azure Sword Hall and the Crimson Phoenix Pavilion had never agreed on anything. They agreed on this: a person who could grow without a ceiling was either the most valuable ally in the realm or the most dangerous enemy."],
		"consequence": "Both sects left envoys in Elyndor. Both would remember an answer, and both would remember silence."
	},
	"q_azure_path": {
		"title": "The Azure answer",
		"lines": ["Grey cloaks and silver pins. The Azure Sword Hall does not hurry, and does not ask twice."],
		"consequence": "The Azure Sword Hall counted you among its allies."
	},
	"q_crimson_path": {
		"title": "The Crimson answer",
		"lines": ["Crimson silk and a smile with an edge. The Crimson Phoenix Pavilion offers warmth, and remembers who accepted it."],
		"consequence": "The Crimson Phoenix Pavilion counted you among its allies."
	},
	"q_archive_seals": {
		"title": "Three questions",
		"lines": ["What did you take? What did you break? Whom did you leave behind? The seals did not want your regrets. They wanted the Chronicle's record."],
		"consequence": "The Archive opened one street at a time, and the figure at the end of the hall turned to face you."
	},
	"q_margin": {
		"title": "The hall of silver glass",
		"lines": ["The Margin offered a clean page and a silence with nothing in it. At the end of the Archive, the choice was made, and the Ledger-glass went quiet."],
		"consequence": "The hall of silver glass fell silent, and the chronicle recorded what happened next.",
		"silent": true
	},
	"q_second_line": {
		"title": "The second line",
		"lines": ["They came out of the barley, out of the riverbanks, out of the cold sand: strangers with bright eyes and no past. Elyndor set a place for each."],
		"consequence": "The world remembers. The old saying is a promise now, and it is being kept one swing of the axe at a time."
	}
}

# The three Archive seals. "truth" is the index of the answer the Chronicle
# recorded. Answers are deliberately plausible: the player is asked to remember
# their own deeds, not to guess a riddle.
const SEALS: Array = [
	{
		"id": "seal_1",
		"question": "What did you take, when no one was watching?",
		"truth": 1,
		"answers": [
			"Nothing. I have taken only what was freely given.",
			"A handful of moonpetal from a field that did not belong to me.",
			"The Old Road's toll, from a warlord who no longer needed it.",
			"Nothing worth remembering."
		],
		"truth_line": "The seal considered the moonpetal, found the answer true, and opened."
	},
	{
		"id": "seal_2",
		"question": "What did you break, and did you mend it?",
		"truth": 2,
		"answers": [
			"Nothing that mattered.",
			"Only the things that were already broken.",
			"The Alpha's reign. The Warlord's road. Not all of it mended yet.",
			"I broke nothing. The world did that on its own."
		],
		"truth_line": "The seal weighed the scattered packs and the empty road, found the answer true, and opened."
	},
	{
		"id": "seal_3",
		"question": "Whom did you leave behind?",
		"truth": 0,
		"answers": [
			"No one. They are right behind me.",
			"Everyone. That is the price of walking forward.",
			"The dead, and they do not need me.",
			"I do not remember their names."
		],
		"truth_line": "The seal trembled, shone, and opened as though pleased."
	}
]

# Sect invitations. The choice is exclusive and is enforced by PlayerData.can_accept.
const SECTS: Dictionary = {
	"azure": {
		"id": "azure",
		"name": "Azure Sword Hall",
		"envoy": "Azure Envoy",
		"quest": "q_azure_path",
		"color": Color(0.42, 0.66, 0.95),
		"motto": "Discipline is the blade. Patience is the hand.",
		"summary": "Grey cloaks, silver pins, and the unhurried air of people used to being agreed with. They value form, restraint, and a clean line.",
		"offer": "The Hall does not ask twice. Walk our forms, and we will teach you where the line ends.",
		"consequence": "The Azure Sword Hall counted you among its allies."
	},
	"crimson": {
		"id": "crimson",
		"name": "Crimson Phoenix Pavilion",
		"envoy": "Crimson Envoy",
		"quest": "q_crimson_path",
		"color": Color(0.92, 0.38, 0.32),
		"motto": "Burn brightly. Leave nothing unspoken.",
		"summary": "Crimson silk, a seal of the Phoenix, and a smile with a different edge. They value boldness, warmth, and the will to begin again.",
		"offer": "The Pavilion remembers who accepted its warmth. Stand with us, and the fire will know your name.",
		"consequence": "The Crimson Phoenix Pavilion counted you among its allies."
	}
}

const MARGIN := {
	"name": "The Margin",
	"epithet": "the absence at the end of the Archive",
	"offer": "You are unwritten. Your page is still open. Come, be free. Let me finish what I started, and you will never have to carry the weight of one more consequence.",
	"refusal": "You cannot unwrite what is held.",
	"good_title": "Unwritten",
	"good_summary": "The Margin flickered, thinned, and drew back into the silver glass like a tide going out.",
	"bad_title": "The Clean Page",
	"bad_summary": "The Margin closed over the hall like still water. Somewhere above, a name faded from the Ledger-glass and did not return."
}

const MARGIN_WHISPERS: Array = [
	"No Alpha to answer for.",
	"No road to mend.",
	"No one to leave behind.",
	"A clean page. A silence with nothing in it.",
	"If nothing is remembered, nothing can be lost."
]

const EPILOGUE_ACTORS: Array = [
	{"name": "The First Unwritten", "role": "villager", "lines": ["I woke in the barley with straw in my hair and no past at all.", "They say you were the first. They say the world remembers now."]},
	{"name": "The Second Unwritten", "role": "villager", "lines": ["The meadow was cold. Then someone set a place for me.", "Is it true the Ledger-glass writes our names now?"]},
	{"name": "The Third Unwritten", "role": "villager", "lines": ["I came out of the riverbank with no memory and a bright, fierce sense of being new.", "Elyndor did not turn me away."]}
]

const FINALE_REQUIREMENTS: Array = ["q_archive_seals"]

const ZONE_ADDITIONS: Array = [
	{"name": PROLOGUE_ZONE, "pos": Vector2(28, -34), "radius": 20.0}
]
