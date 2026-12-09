# Embers of Grace — First 20 Minutes (draft outline)

Structure: top-down exploration and dialogue between scenes; fights use the existing grid combat.
Target length: about 20 minutes on a first play.

| # | Scene | Type | Est. time |
|---|-------|------|-----------|
| 1 | Prologue: the Burning Sky | Cutscene (text over art) | 1 min |
| 2 | The Ditch Road | Exploration + tutorial fight | 5 min |
| 3 | Ashby village | Exploration + dialogue | 5 min |
| 4 | The Chapel | Story scene | 3 min |
| 5 | Nightfall at Ashby | Grid battle | 5 min |
| 6 | The Road South | Closing scene | 1 min |

## 1. Prologue: the Burning Sky
Normandy, 1348. Text cards over a dark sky: a great host in heaven has fallen to fighting
itself, and its embers are falling on France. The plague follows the embers.
Ends on Aldric, alone, watching a red light fall beyond the hills.

## 2. The Ditch Road
- **Who:** Aldric, a knight stripped of his spurs after a lost battle, now living by robbery.
- **Explore:** a muddy road, an overturned cart, crows. Teaches movement and interacting (E/Space).
- **Fight (tutorial):** two starving brigands try to take Aldric's horse. Teaches the
  action menu (Move / Attack / Wait) and the weapon triangle. Aldric only.
- **Hook:** among the brigands' loot is a small carved wooden bird. Aldric pockets it without knowing why.

## 3. Ashby village
- **Explore:** a village with plague marks painted on doors. Three to four talkable NPCs:
  - a gravedigger who has stopped counting;
  - a woman who says the priest "went strange" a week ago;
  - a boy who sells Aldric bread and says a girl in the chapel "talks to the birds."
- **Optional:** a locked house (loot: a healing poultice, the first item).
- Gate: the chapel door is the only way on.

## 4. The Chapel
- Aldric finds **Elara**, about twelve, tending the dying alone. The priest is gone.
- She already knows his name. She asks for her wooden bird back.
- First Grace moment: she touches a dying man and his fever breaks. Aldric doesn't
  believe what he sees; the player does.
- Elara asks Aldric to take her south to Avignon. He refuses — until the bells ring
  backwards at dusk.

## 5. Nightfall at Ashby (main battle)
- **Map:** village square, with houses as blocking terrain.
- **Enemies:** the villagers' dead, risen and wrong (re-skinned enemy units), led by the
  missing priest, who has become something else (a tougher "boss" unit).
- **Goal:** survive 6 turns or defeat the priest.
- Elara joins as a playable unit; her staff heals instead of attacking (uses existing `has_grace`).
- Teaches: protecting a fragile unit, Elara's healing.

## 6. The Road South
Dawn. Ashby burns behind them. Aldric says he'll take her as far as the next town, no farther.
Elara gives him the wooden bird to keep. Title card: **Embers of Grace**.

---

## What this means to build
1. **Overworld:** a top-down player controller, tile maps for the road, village and chapel, and interactable objects/NPCs.
2. **Dialogue system:** text box with speaker name, dialogue data in JSON files under `data/`.
3. **Scene flow:** a `GameState` autoload that moves between cutscene → overworld → battle → overworld, plus story flags.
4. **Combat changes:** load battles from data (map, units, win condition), enemy AI (right now enemy turns are skipped),
   win/lose screens, Elara's heal action, and a "survive N turns" goal.
5. **Art:** placeholder pixel art generated in code (as the units already are) until real sprites exist.
