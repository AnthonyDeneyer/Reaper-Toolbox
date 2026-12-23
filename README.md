# Toolbox

Scripts REAPER de DEMUTE. Un seul repo, un dossier par catégorie.

| Script | Rôle | ReaImGui |
|---|---|---|
| **Dialogue** / [DM_DialogueLeveler](Dialogue/DM_DialogueLeveler) | Leveling et QC de dialogues par lots (peak / loudness) | oui |
| **FX** / [DM_FX_Link](FX/DM_FX_Link) | Lie plusieurs instances du même plugin (track, input et take FX) | oui |
| **Items** / DM_Items - Reposition | Espace les items comme un random container Wwise : ordre, délai, trigger rate ou crossfade aléatoires | oui (0.10+) |
| **Items** / DM_Items - Randomize envelope | LFO ou motif aléatoire sur les enveloppes de take | oui (0.10+) |
| **Items** / DM_Items - Render in place selected items | Glue chaque item sélectionné avec ses take FX, pre-roll et tail | oui (0.10+) |
| **Items** / DM_Items - Shepard Tone | Construit un Shepard tone à partir de l'item sélectionné | oui (0.10+) |
| **Items** / DM_Items - Trim from Anchor | Trim les items autour du snap offset, du début ou de la fin | oui |
| **Markers** / DM_Markers - Add at start of selected items | Ajoute un marqueur au début de chaque item sélectionné | non |
| **MIDI** / [DM_MIDI_PerformanceEditor](MIDI/DM_MIDI_PerformanceEditor) | Édite les performances MIDI MPE : enveloppes, vélocité, patterns, auto channel (SWS) | oui (0.10+) |
| **MIDI** / [SBS_Midi to Sheet Music](MIDI/SBS_Midi%20to%20Sheet%20Music) | Affiche les tracks MIDI du projet en partition | oui (0.10+) |
| **Session** / [DM_Session - Prepare Video Regions](Session/DM_Session%20-%20Prepare%20Video%20Regions) | Duplique les items avec espacement, régions et marqueurs | oui |
| **Subproject** / DM_Subproject - Rename Pieces | Renomme les morceaux de subproject d'après l'item qu'ils couvrent | non |
| **Takes** / DM_Takes - Align stretch markers to markers | Cale les stretch markers sur les marqueurs de projet les plus proches | non |
| **Takes** / DM_Takes - Reset gain to 0dB | Remet le volume des takes à 0 dB, polarité conservée | non |
| **Tracks** / DM_Tracks - Create bus above selected tracks and send to it | Crée un bus au-dessus des tracks sélectionnées et les y envoie | non |

## Installation

REAPER : *Actions > Show action list > New action > Load ReaScript*, puis choisir le `.lua`.
ReaImGui s'installe avec ReaPack (dépôt ReaTeam Extensions).

Les specs du Dialogue Leveler (`DM_DialogueLeveler_Specs.toml`) restent en local et sont ignorées par git.
Sans ce fichier, le script en crée un avec ses valeurs par défaut au premier lancement.

## Conventions

- **Nom** : `DM_<Catégorie> - <Action>.lua`, dans le dossier `<Catégorie>/`.
- **Plusieurs fichiers** : un sous-dossier au nom du script, dans sa catégorie.
- **En-tête** : `@description`, `@author`, `@version`, `@about` ; `@noindex` pour les modules.
- **Commits** : commencer par le nom du script, ex. `DM_Items - Trim from Anchor: fix ...`.
- **Branches** : temporaires, une par modif (`trim-from-anchor/fix-xyz`), fusionnées dans `main`.

Historique d'un seul script :

```
git log -- "Items/DM_Items - Trim from Anchor.lua"
```

## Historique importé

`DM_DialogueLeveler` (repo `ReaDialogLeveler`), `DM_Session - Prepare Video Regions`
(repo `Reaper Video Setter`) et `DM_MIDI_PerformanceEditor` (repo local) ont été importés avec tous leurs commits. Le hash d'origine
est dans la ligne `Imported-From` de chaque message.
