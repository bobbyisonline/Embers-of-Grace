# Embers of Grace — Chapter 2: The Toll

The world and the rules for embers are in `STORY.md`. Chapter 1's ending runs straight into this chapter.
Target length: about 30 minutes on a first play.

**The idea:** Staithe, a walled town at a river crossing, where nobody has died in nineteen days. The plague is inside
the walls like everywhere else. The sick just don't die of it. In Ashby, Elara's ember saved a life. Here the merciful
thing is to let people go.

| # | Scene | Type | Music |
|---|-------|------|-------|
| 1 | The River Road | Exploration + small fight | river_road, skirmish |
| 2 | Staithe | Exploration + dialogue | staithe |
| 3 | The Tollhouse | Story scene + choice | tollhouse |
| 4 | The Bridge at Night | Grid battle | bridge |
| 5 | The Far Bank | Closing scene | dawn |

## 1. The River Road
- Elara and Gristle walk with Aldric. She crossed the river here a month ago, by ferry.
- **Fight:** three deserters have cornered a lone soldier, who starts hurt. Rout them without losing anyone.
- **Perrin** joins: a bridge guard who walked off the job. Carries a lance. Her mother is one of those who can't die.

## 2. Staithe
- A busy market town that gets worse the longer you look. Almost nobody speaks. The baker, the physician (gives
  2 Poultices), the man in the alehouse and Perrin's mother are only seen. Agnes, whose father is still talking, and
  the merchant are the only townspeople with lines.
- **Aldric's way out:** a merchant offers him work to the coast, leaving at dusk. Talking to him adds lines with Elara,
  in the tollhouse and at the end.
- **Gate:** walk onto the bridge and you come back off it. After that, the tollhouse opens.

## 3. The Tollhouse
- Corwin's daughter Linnet was dying. He picked up an ember and said: let nobody cross over. He only meant her.
- He shut it in the toll lantern at the far end of the bridge. Elara carries an ember, so the bridge can't turn her back.
- He asks what happens to Linnet then. Nobody answers.
- **Choice:**
  - *Tell him about the gate* (`told_thornby`): Aldric tells the story of Thornby. Corwin stands aside, and the bridge
    is easier to cross.
  - *"We're putting out that light."* (`toll_refused`): Corwin fights, and there's one more of the held.

## 4. The Bridge at Night
- Party of three. **Goal:** get Elara to the lantern. Nobody has to be defeated.
- The held get up again two turns after they're struck down, and more come from behind on turns 2, 4 and 6.

## 5. The Far Bank
The bells ring for a hundred and twelve people. Some bless Elara and some curse her. Perrin comes too. The wooden bird
has turned its head.

## Where it lives
- Dialogue: `data/dialogue/chapter2.json`
- Areas: `river_road`, `staithe`, `tollhouse`. Battles: `river_road`, `bridge`. Cutscene: `far_bank`.
