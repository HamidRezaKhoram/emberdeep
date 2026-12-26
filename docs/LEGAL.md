# Legal notes

Not legal advice. Check before any commercial release.

## Game rules: SRD 5.2.1 (CC-BY-4.0)

Emberdeep's mechanics come from the System Reference Document 5.2.1, which Wizards of the
Coast released under the Creative Commons Attribution 4.0 International license. The only
condition is attribution, commercial use is allowed, and the license can't be revoked.

Attribution statement (shown in the game's Credits screen, from `game/data/credits.json`, and in
the README; `tests/test_ready.gd` checks the three say the same, word for word):

> This work includes material from the System Reference Document 5.2.1 ("SRD 5.2.1") by
> Wizards of the Coast LLC, available at https://www.dndbeyond.com/srd. The SRD 5.2.1 is
> licensed under the Creative Commons Attribution 4.0 International License, available at
> https://creativecommons.org/licenses/by/4.0/legalcode.

In December 2026 this was compared with the "Legal Information" page of the SRD 5.2.1 (as
transcribed online; the PDF itself could not be opened from the machine that checked) and it
matches word for word, except that the PDF sets the quotation marks around "SRD 5.2.1" as curly
quotes. Recheck against the PDF before a commercial release.

Next to it, the Credits screen and the README say: "Emberdeep is not affiliated with or endorsed by Wizards of the Coast."

## The Godot Engine and what it bundles

Godot is MIT licensed, and its license asks every game to include its copyright and license
notice (Godot's "Complying with licenses" page: in the credits screen is fine). Godot is also
built from third-party components (FreeType, ENet, Mbed TLS, HarfBuzz, zlib, ...), many of which
ask for their copyright and license text in the product's documentation, and the FreeType
License asks for the line "Portions of this software are copyright © <year> The FreeType Project
(www.freetype.org). All rights reserved.". The Credits screen reads all of this from the running
engine (`Engine.get_license_text()`, `get_copyright_info()`, `get_license_info()`), so it is
always the notice of the engine actually shipped: Godot's notice word for word under "This game
uses Godot Engine, available under the following license:", the FreeType line, every component
with its copyright holders and license, and the full text of each license ("Full license texts").
`scripts/export-all.sh --package` also writes the same text to `Emberdeep-<version>-licenses.txt`
next to the builds.

## What we must not use

- The names "Dungeons & Dragons", "D&D", their logos or trade dress, in the title, store page or
  branding. Describe the game as "compatible with fifth edition" or "uses the 5E SRD".
- Content that is not in the SRD: named settings, characters, and monsters the SRD leaves out.
  If a creature isn't in the SRD 5.2.1, design our own instead.
- The separate "Basic Rules": they are not under Creative Commons.
- Item lists, tables, settings, names or text from other games or books that are not under an
  open licence, even though Emberdeep is played among friends and not sold: the repository is
  public, and the work is still someone's. Items come from the SRD 5.2.1, CC BY material with its
  credit, or are our own ([DESIGN_NOTES 9.5](DESIGN_NOTES.md#95-items-loot-and-where-they-come-from)).
  Share-alike (CC-BY-SA) and OGL 1.0a material is not mixed into the data files.

## Data files

`game/scripts/ui/status_icons.gd` (`FALLBACK`) holds one-line summaries of the SRD 5.2.1
conditions (Rules Glossary, Conditions) and of Concentration, for the statuses that `data/rules/conditions.json` (0.8.0 T1) doesn't hold; they are derived from the SRD, marked so in
the file. `Rules.area()` and `Rules.cover()` (`game/scripts/core/rules.gd`) put the SRD 5.2.1's
Areas of Effect (Rules Glossary: Cone, Cube, Emanation, Line, Sphere, and the Area of Effect
entry's blocked lines) and Cover on the grid; the grid templates and the corner test are ours,
the SRD gives none (checked December 2026 at rules.omnisgm.com).

`game/data/srd/` (monsters, skills, and in `spells.json` 34 Cleric and Wizard spells (7 cantrips
and 27 of levels 1-3, under their SRD names) from the SRD 5.2.1 section Spells, with the
Cleric's and Wizard's spellcasting tables, spellbook and Arcane Recovery from Classes), `game/data/rules/heroes.json` (classes, species,
backgrounds, Origin feats and which are Repeatable, weapons (the Shortbow's, Longbow's and
Scimitar's numbers too), armor (Studded Leather too), the standard array and its per-class
assignment, the Point Cost table and budget, the Fighter's starting equipment B, Second Wind, and
under `levels` the Character Advancement XP thresholds, Fixed Hit Points by Class, the Ability
Score Improvement feat and the class features of levels 2-5 with each features table's columns,
from the SRD 5.2.1 sections Character Creation, Classes, Character Origins, Feats and Equipment;
the cantrips' Cantrip Upgrade is in `spells.json`) and the `consumables` in
`game/data/rules/items.json` hold rules data derived from the SRD. The
character-creation-by-hand rules (Point Cost, Standard Array in any order, the background's
increase, class skill lists and counts, Keen Senses, Skillful, Versatile, Repeatable feats,
Expertise, starting equipment options) were checked in December 2026 against the SRD 5.2.1 as
converted at rules.omnisgm.com; recheck against the PDF before release. The spells' numbers
(range, casting time, duration, damage, saves, areas, upcasting) and the casters' tables were
checked the same way on 2026-12-25, from the conversion's source files (`07_Spells.md`,
`03_Cleric.md`, `12_Wizard.md`); each spell's `_srd` paraphrases the rule in our own words and
says what is played. Recheck against the PDF before release. Each file says where it came from. `game/data/settings/` holds original setting text (see below), not SRD text.

`game/data/srd/monsters.json` holds only creatures in the SRD 5.2.1's index of stat blocks, under
their SRD names; each entry records its SRD 5.2.1 page in `_srd`. The numbers were checked in
December 2026 against the stat blocks Wizards of the Coast publishes on D&D Beyond for the same
creatures, which the SRD 5.2.1 reproduces (the SRD PDF's own creature pages could not be read from
the machine that did the check); recheck against the PDF before release. The SRD 5.2.1 has no
Orc stat block, so the earlier placeholder `orc` was removed. The engine simplifies each creature
to its main melee attack and, where its stat block has one, its ranged or thrown attack (the
`ranged` entries were checked against the SRD 5.2.1 stat blocks hosted at rules.omnisgm.com in
December 2026); that is our adaptation, not SRD text. The combat rules played in G7 (ranged
attacks, Opportunity Attacks, Disengage, Bonus Actions, Reactions, spell attack and save DC) were
read in the same conversion of the SRD 5.2.1 (Playing the Game, Rules Glossary, Spells, Classes,
Equipment); recheck against the SRD 5.2.1 PDF before release, like the monsters.

0.12.0 track T5 adds ten SRD 5.2.1 stat blocks of CR 1/8 to 1 for the biomes (`biome_only`: met
only where a biome's creature weights name them): Violet Fungus, Swarm of Bats, Swarm of Rats, Swarm
of Insects, Rust Monster, Specter, Giant Crab, Sahuagin Warrior (key `sahuagin`), Ice Mephit and
Steam Mephit, under their SRD names, each with its saves, defenses and traits. Written in December
2026 from the SRD 5.2.1 and checked number by number against the **5e-bits/5e-database** dataset's
`src/2024/en/5e-SRD-Monsters.json` (github.com/5e-bits/5e-database, MIT License, Copyright (c)
2018-2020 Adrian Padua, Christopher Ward, as for the items below; nothing of its text copied). Their
`_srd` pages are estimated from that dataset's order (it follows the SRD's) and every entry is
marked `_check: true`: recheck the pages against the PDF before release. The Shrieker Fungus (CR 0,
below the depth caps) and a Winter Wolf pup (not in the SRD 5.2.1) were left out. The worlds' names,
descriptions and voices for them, their instincts and the stand-in tokens
(`scripts/make-creature-tokens.py`) are original.

0.10.0 adds five SRD 5.2.1 stat blocks of CR 3 for the lairs (`lair: true`): Owlbear, Green Hag,
Wight, Winter Wolf and Hobgoblin Captain, read in December 2026 at rules.omnisgm.com (the SRD 5.2.1
conversion, CC-BY-4.0), under their SRD names; the worlds' names for them ("Housekeeper of the
Hill", "Seated King", "White Wolf of the North", "Goblin King") and every line they speak are
original text. Their `_srd` page numbers are estimated from the A-Z order, and the numbers too
must be rechecked against the SRD 5.2.1 PDF before release.

`game/data/rules/balance.json` (`encounters`) holds two SRD 5.2.1 tables as numbers: *XP Budget
per Character* (Gameplay Toolbox, Combat Encounter Difficulty, Step 2: levels 1-20, Low /
Moderate / High) as `xp_budget_per_character`, and *Experience Points by Challenge Rating*
(Monsters, Parts of a Stat Block, Challenge Rating) as `xp_by_cr`; their `_note`s say so. The
numbers were checked in December 2026 against the SRD 5.2.1 text as converted at
rules.omnisgm.com (the SRD PDF could not be read from the machine that did the check); recheck
against the PDF before release. How Emberdeep spends that budget (depth bands, the share, breather
rooms, group caps) is our own, not SRD text.

`game/data/srd/traps.json` holds rules data derived from the SRD 5.2.1: five traps from the
Gameplay Toolbox (Poisoned Needle, Poisoned Darts, Hidden Pit, Spiked Pit, Collapsing Roof: their
severity, triggers, detection and disarm checks, saves, damage and higher-level versions), and
Thieves' Tools from Equipment, Tools (Dexterity; Pick a lock, DC 15; Disarm a trap, DC 15; Tool
Proficiency's Advantage with a matching skill), with the Rogue's and the Criminal background's
proficiency (Classes, Character Origins). The DCs for forcing a locked door (Strength (Athletics))
and finding a secret door (Wisdom (Perception)) follow Playing the Game (Typical Difficulty
Classes, Medium 15; finding hidden objects; the Search action) and the Rules Glossary (Search,
Study, Passive Perception). Each entry's `_srd` says what Emberdeep simplified (traps sit on
doors, the Poisoned condition and the Falling Net are left out). Checked in December 2026 against
the SRD 5.2.1 text as converted at rules.omnisgm.com; recheck against the PDF before release.
The door kinds' odds, noise, stairs and levels are our own, not SRD text.

`game/data/rules/conditions.json` (0.8.0 T1) holds rules data derived from the SRD 5.2.1 Rules
Glossary: the conditions Blinded, Frightened, Grappled, Incapacitated, Invisible, Paralyzed,
Poisoned, Prone, Restrained and Unconscious, each as effect flags with a one-line summary in our
own words and its glossary entry cited in `_srd`, plus Playing the Game's Dropping to 0 Hit Points
(Unconscious until a hero regains HP; damage at 0 HP). The saving-throw proficiencies in
`heroes.json` come from each class's Core Traits table; the weapons' damage types from Equipment,
Weapons; Dwarven Resilience and Brave from Character Origins. The `defenses` section of
`monsters.json` holds each creature's saving throws, damage types, resistances, vulnerabilities and
immunities and condition immunities from its stat block (Monsters A-Z and Animals). All were read in
December 2026 in the SRD 5.2.1 as converted at rules.omnisgm.com (D&D Beyond and the PDF could not
be reached from the machine that did the check); recheck against the PDF before release. How long a
condition lasts outside a fight, standing up at the start of a turn, the sight-needing skills and
the other choices marked "(ours)" in docs/DATA.md are our own, not SRD text.

0.8.0 track T3 (traits and features) adds rules data derived from the SRD 5.2.1: the `traits`
section of `game/data/srd/monsters.json` (each creature's type and size, the traits played, its
melee attacks with their damage of other types, conditions and Multiattack: Monsters A-Z and
Animals, each entry's `_srd` naming its stat block), and in `game/data/rules/heroes.json` the
`extra_weapons` (Equipment, Weapons table: damage and properties), `weapon_mastery` (Equipment,
Mastery Properties; the Fighter's and Rogue's Weapon Mastery tables), `fighting_styles` (Feats,
Fighting Style feats: Archery, Defense, Great Weapon Fighting), `divine_orders` and the Cleric's
Turn Undead, Sear Undead, Disciple of Life and Preserve Life (Classes, Cleric; Life Domain), and
`sizes` (Character Origins: each species' size). The actions Help, Shove (Unarmed Strike),
escaping a grapple and Surprise follow the Rules Glossary and Playing the Game. Checked in
December 2026 against the SRD 5.2.1 text as converted by the OmnisGM rules project (rules.omnisgm.com
and its published source files); recheck against the PDF before release. What Emberdeep chooses
itself (when a creature uses which attack, that the masteries apply on their own, a Protector's
Chain Mail, how Preserve Life divides its pool, all Undead in range being turned) is our own, not
SRD text; DATA.md marks it "(ours)".

`game/data/rules/storyteller.json` (`inspiration`) follows Heroic Inspiration from the SRD 5.2.1
(Rules Glossary and Playing the Game: expend it to reroll a die immediately after rolling it and
use the new roll; one at a time; with Advantage or Disadvantage, one of the d20s), checked in
December 2026 against the SRD 5.2.1 text as converted at rules.omnisgm.com; recheck against the
PDF before release. Arming the reroll ahead of time, the lowest d20, the GM's limits and the
storyteller's lines are our own, not SRD text.

`game/data/rules/glossary.json` (0.9.0 T3, the tooltips' keywords: Advantage, Bloodied, Cover,
Concentration, Opportunity Attack, Reaction, Saving Throw and the rest) is written in our own
words after the SRD 5.2.1's Rules Glossary and Playing the Game (CC-BY-4.0, credited above and in
the file's `_srd`); its conditions come from `conditions.json`. The terms the SRD names and the
game doesn't play yet are marked `played: false`. The intent icons (`game/art/ui/intents/`,
drawn by `scripts/make-intent-icons.py`) are our own drawings; the idea of showing a foe's next
move over it is borrowed from Slay the Spire (a design idea, no art or text of theirs).
The action bar's icons (`game/art/ui/actions/`, 0.9.0 T2, drawn by
`scripts/make-action-icons.py`) are our own drawings too; the HUD's layout at the window's edges
(party frames bottom-left, an action bar with key pictures, a folding story page) follows common
practice in tactics games (design ideas only, no art or text of anyone's).
The item icons (`game/art/items/`, 0.11.0 T5, drawn by `scripts/make-item-icons.py`) are our own
drawings as well, and the offline storyteller's item lines (`data/rules/storyteller.json`
`item_lines`) our own text; no game-icons.net or other third-party icon is used.

### The item catalogue (0.11.0)

`game/data/srd/equipment.json` and `game/data/srd/magic_items.json` hold material from the System
Reference Document 5.2.1: the Equipment chapter's coins, every weapon of the Weapons table with its
damage, properties, mastery and range, every armour of the Armor table and the Shield, the tools,
the Adventuring Gear table (with the Ammunition table and the equipment packs' contents), with
their names, prices and weights; and every magic item of the Magic Items chapter under its SRD
name, with its category, rarity and attunement, and its value from the Magic Item Rarities and
Values table. Each entry's `_srd` gives its SRD 5.2.1 page. The attribution the SRD 5.2.1 asks
for, which applies to these files as to the rest of the rules data, is:

> This work includes material from the System Reference Document 5.2.1 ("SRD 5.2.1") by
> Wizards of the Coast LLC, available at https://www.dndbeyond.com/srd. The SRD 5.2.1 is
> licensed under the Creative Commons Attribution 4.0 International License, available at
> https://creativecommons.org/licenses/by/4.0/legalcode.

It is shown in the Credits screen and the README (above), and each file's `_note` names its source
and licence. Every `text` (one line per item) is our own summary, not SRD wording; the numbers the
engine reads (`bonus`, `heal`, `charges`, `sets_score`, save DCs) are the SRD's. The files hold
nothing outside the SRD 5.2.1: two items the ROADMAP named, Gloves of Thievery and a Potion of Fire
Breath, are in other books and not in the SRD, so they were left out (and so were three the items
engine had guessed at: the Sentinel Shield, the Driftglobe and the Elixir of Health). In their place
the classic dungeon has two items of **our own**, with our own names, words and numbers, never
called SRD: Lockwhisper Gloves (+3 to Sleight of Hand and to Thieves' Tools checks) and the Ember
Draught (a breath of fire at 15 ft, 3d6, twice), in `data/rules/loot.json` `classic_magic_items`
and `data/rules/items.json` (each entry's `_ours` says so).

### Our own items: curios and the worlds' magic items (0.11.0)

The 100 curios (each world's d20 `items` table and the classic dungeon's `classic_curios` in
`data/rules/loot.json`), the worlds' 18 magic items (`magic_items` in each `data/settings/*.json`)
and the classic dungeon's two are original to Emberdeep: written for it, in the SRD's format, with
no text from any book or game. A world item that "plays as" an SRD item (`as`) borrows only that
item's rules, which are the SRD's (CC-BY-4.0, credited above). The loot tables and the starting
gear table are ours too: the SRD 5.2.1 has no treasure tables and no trinket table.

How it was checked (December 2026): the lists, names, rarities and attunement were compared
entry by entry with the **5e-bits/5e-database** dataset's SRD 5.2 files
(github.com/5e-bits/5e-database, archived; commit a6212be; `src/2024/en/5e-SRD-Magic-Items.json`
and `5e-SRD-Equipment.json`), whose licence file is the **MIT License** (Copyright (c) 2018-2020
Adrian Padua, Christopher Ward), the SRD content in it being the SRD's own CC-BY-4.0 material.
Nothing of that dataset's text was copied; it served as a checklist. Where it disagreed with the
SRD 5.2.1 as we know it (several weapon and gear prices, the Sling's damage type, the Trident's die,
Hide Armor's kind), the SRD 5.2.1 value is used and the entry is marked `_check: true` where we were
unsure. The page numbers are estimated from each chapter's order, because the SRD PDF could not be
opened from the machine that wrote the files (its host was not reachable). Recheck the `_check`
entries and the pages against the PDF before any release.

## Settings and design references

`game/data/settings/*.json` and `docs/settings/` are original text written for Emberdeep. They
borrow folk motifs (not sentences) from public-domain works, cited in each file's `sources`:
the Mabinogion (trans. Charlotte Guest), *Fairy and Folk Tales of the Irish Peasantry* (ed.
W. B. Yeats), *The Princess and the Goblin* (George MacDonald), the *Kalevala* (trans. J. M.
Crawford), *Beowulf* (trans. F. B. Gummere) and *The Story of Grettir the Strong* (trans.
E. Magnússon and W. Morris). These were published before 1929 and their authors and translators
died more than 70 years ago, so they are public domain in the US and in life+70 countries. We use
the texts only, never the illustrations in modern editions. Monster stats stay SRD 5.2.1; the
settings only rename them (in play, a creature keeps its SRD key and numbers and shows the
setting's name). `game/data/rules/instincts.json` (what each creature wants) is original text too.
The loader refuses the "D&D" trademark anywhere in a setting's text.

`docs/DESIGN_NOTES.md` draws ideas from open game-master guides, summarised in our own words.
No text from them is copied into the repository. Ideas and game mechanics are generally not
protected by copyright, so their licenses should ask nothing of us; we credit them anyway:

- *The Lazy GM's Resource Document* by Michael E. Shea of SlyFlourish.com, CC-BY-4.0.
- *Dungeon World* by Sage LaTorra and Adam Koebel, CC-BY-3.0.
- *Fate Core System* by Evil Hat Productions, CC-BY-3.0.
- *Blades in the Dark* SRD by John Harper (One Seven Design), CC-BY-3.0.
- *Ironsworn: Delve* by Shawn Tomkin (SRD and theme/domain card text), CC-BY-4.0.
- *Cairn* by Yochai Gal, CC-BY-SA-4.0.

**If anyone later copies or adapts actual text** from one of these, add that source's own
attribution statement word for word (each source's license page gives it; Fate and Blades ask
for a specific block). Do not put Cairn text in the repository: CC-BY-SA would make the file it
lands in share-alike. Do not use sources under non-commercial licenses (Principia Apocrypha, the
full Ironsworn rulebooks), and do not use works that are public domain only in the US (for
example Lord Dunsany, died 1957, or Hope Mirrlees, died 1978) as sources of text.

## Button pictures and colours

The button pictures the game draws itself (`game/scripts/ui/glyphs.gd`: key caps, pad buttons and
a 5x7 pixel font) are original work, MIT like the code. The layouts they name (A/B/X/Y,
Cross/Circle/Square/Triangle, L1/R1) are the controllers' button names, used only to tell players
which button to press; no console maker's logo or artwork is drawn.

`scripts/fetch-glyphs.py` can add Kenney's **Input Prompts** (www.kenney.nl), whose page and the
Kenney support page state they are **CC0 1.0** (public domain: no credit required, which we give
anyway in `CREDITS.md`; Kenney's logo is not used). The licence was read on kenney.nl for the
0.7.0 research ([DESIGN_NOTES 8.5](DESIGN_NOTES.md#85-assets-open-licences-stand-ins-the-owner-swaps));
the build machine of 0.7.0 couldn't reach kenney.nl, so no Kenney file is in the repository yet,
and whoever runs the script should glance at the licence on the page again (the script records
it per file in `game/art/ui/glyphs/SOURCES.json`).

The status icons for conditions (`game/art/ui/status/`, 0.8.0 T1) are original stand-ins drawn by
`scripts/make-placeholders.py` and, in code, by `StatusIcons` (MIT like the code).
`scripts/fetch-status-icons.py` can add icons from **game-icons.net**, **CC BY 3.0**: each icon's
author must be credited ("Icons made by {author}. Available on https://game-icons.net"); the script
records author, icon and licence per file in `game/art/ui/status/SOURCES.json` and prints the credit
lines for `CREDITS.md` and `game/data/credits.json`. The licence comes from the 0.8 research
([DESIGN_NOTES 8.5](DESIGN_NOTES.md#85-assets-open-licences-stand-ins-the-owner-swaps)); the build
machine of 0.8.0 T1 couldn't reach game-icons.net, so no file of theirs is in the repository yet, and
whoever runs the script should read the licence on the site again first.

The heroes' paper-doll layers (`game/art/tokens/layers/`, 0.9.0 T5) are original stand-ins drawn by
`scripts/make-placeholders.py` (MIT like the code) and, in code, by `HeroLooks` (0.10.0 adds the
Tiefling's horns and tail and the Dragonborn's snout and horns, also ours). The skin ramp in
`game/data/rules/looks.json` is after the **Monk Skin Tone Scale** by Dr. Ellis Monk with Google
(skintone.google), released under **CC BY 4.0**, credited on the Credits screen and in
`CREDITS.md`: 0.9.0 took its ten tones and added two; 0.10.0 respaced the twelve to even
lightness steps over the scale's range (adapted, as CC BY 4.0 allows, and credited as such). The
Orc, Goliath, Dragonborn and Tiefling tones and every other list are ours.
The species (Gnome, Goliath, Orc; 0.10.0: Dragonborn, Tiefling) are SRD 5.2.1 Character Origins,
under the attribution above, and so are the cantrips Poison Spray and Chill Touch added for the
Tiefling's legacies (SRD 5.2.1 Spells); the looks are ours (the SRD gives species no appearance
options, only that a Dragonborn's ancestry shows in its look).

The colours come from the Okabe-Ito set (Masataka Okabe and Kei Ito, *Color Universal Design*,
2002), a published list of colours, not a work that needs a licence. The colour-vision simulation
is the published model of Machado, Oliveira and Fernandes (2009) and the colour difference is
CIEDE2000 (Sharma, Wu and Dalal, 2005), both implemented from their papers' formulas.

## Fonts

`game/ui/fonts/`, all under the SIL Open Font License 1.1, each with its licence text beside it
(shipped in exports too: `export_presets.cfg` includes `ui/fonts/*.txt`), all unmodified, so
their Reserved Font Names stay, and listed in `CREDITS.md` and on the Credits screen:

- **Atkinson Hyperlegible** (Regular, Bold, Italic, Bold Italic, version 1.006) by the Braille
  Institute of America (designed with Applied Design Works), from Google Fonts' repository
  (`google/fonts`, `ofl/atkinsonhyperlegible`; `OFL-AtkinsonHyperlegible.txt`): interface text
  when chosen in Settings > Display > UI font (the default in 0.9.0).
- **Open Sans** (the variable font, weight and width axes) by The Open Sans Project Authors, from
  `google/fonts`, `ofl/opensans` (`OFL-OpenSans.txt`; renamed `OpenSans-Variable.ttf`, a file
  name, not a font name): all interface text by default since 0.10.0, and the fallback for
  symbols Atkinson Hyperlegible lacks. The game draws it with one pixel less line spacing (a
  FontVariation setting at run time; the font file itself is unmodified).
- **IM FELL English** (Roman, Italic) and **IM FELL English SC** by Igino Marini, from Google
  Fonts (`OFL.txt`): titles, headings of 28 px or more and the game master's voice.

Godot's built-in default font, also Open Sans, is compiled into the engine under the same licence
and credited with the engine's components on the Credits screen. The files come from
`raw.githubusercontent.com/google/fonts/main/ofl/...`; `scripts/fetch-fonts.py` fetches them
again and checks each against the SHA-256 of the files shipped.

## AI-generated text

GM narration is generated at play time, on the host's chosen provider. With the Claude provider,
game state and player text are sent to Anthropic's API under the host's own API key and terms.
With Local LLM or Offline, nothing leaves the host's machine. The Settings screen says this for
each provider (`SettingsScreen.PROVIDERS`), and warns when the local model's URL is another machine.

## Sound files and their licences

Every file under `game/audio/` is listed in `game/audio/STANDINS.json` with its source and licence
([ASSETS.md](ASSETS.md#the-sound-manifest)). Allowed: CC0, CC-BY 3.0 or 4.0 (each author credited
in `CREDITS.md` and on the Credits screen), OFL, and the owner's own work; never a
non-commercial (NC), share-alike (SA) or GPL licence, which would bind the files or bar selling
the game. A stand-in's licence is read on its own page and in its pack's licence file when it is
fetched (`scripts/fetch-standins.py` refuses a pack whose page or `License.txt` doesn't state
CC0), and `tests/test_sound.gd` checks the manifest and the credits. Kenney's packs are CC0:
credit is optional and given anyway, without Kenney's logo. As of 0.7.0 every sound is still
generated by `scripts/make-placeholders.py` (no third-party audio ships).

## Code license

The code in this repository is MIT licensed (see `LICENSE`). Art, audio and data may carry their
own licenses; list them in `CREDITS.md` as they are added.
