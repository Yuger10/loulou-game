# Notices

## Licence de cothon

Copyright (c) 2026 Amrou Ouni. All rights reserved. Tous droits réservés.
SPDX-License-Identifier: LicenseRef-Cothon-Proprietary

Cothon (playbook, skills, scripts, presets, rôles, documentation) est propriétaire : aucune licence n'est accordée pour l'utiliser, le copier, le modifier, le publier, le distribuer ou le vendre, en tout ou en partie, sans l'accord écrit préalable du titulaire des droits. Deux exceptions, ci-dessous : les fichiers que cothon pose chez un projet sont sous licence MIT, et ce qui est adapté de projets tiers reste sous leur licence MIT. Décisions : ADR 0033 et 0034.

## Sources adaptées

Certaines procédures de cothon sont adaptées, réécrites en français, des projets ci-dessous, tous sous licence MIT. Les skills et l'agent adaptés nomment leur source dans leur corps ; ce tableau couvre aussi les gabarits et les sections du playbook. Décision : ADR 0004.

| Projet | Copyright | Adapté dans |
|---|---|---|
| [iagormoraes/kitchen-agents](https://github.com/iagormoraes/kitchen-agents) | (c) 2026 Iagor Moraes | `skills/grilling-before-spec`, `skills/correcting-to-checks`, `agents/spec-taster.md`, gabarits de spec et de plan, playbook 4.1, 5.4, 5.5, 6.2, 6.3, 6.4, 7.3, options « agents en parallèle » et « adversaire » de `docs/reference/routage-et-options.md` |
| [cursor/plugins : pstack](https://github.com/cursor/plugins/tree/main/pstack) | (c) 2026 Lauren Tan | via kitchen-agents : interrogatoire, `correct` (échelle des parades), preuves |
| [mattpocock/skills](https://github.com/mattpocock/skills) | (c) 2026 Matt Pocock | via kitchen-agents : `grilling`, `retro`, `code-review` |

## Licence MIT (s'applique aux trois)

Copyright (c) 2026 Iagor Moraes

Copyright (c) 2026 Lauren Tan

Copyright (c) 2026 Matt Pocock

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Fichiers posés chez un projet

Ce que cothon pose chez un projet est sous licence MIT, texte de SPDX ci-dessous : scripts et adaptateurs (`.cothon/bin/`), hooks, presets et fichiers qu'ils génèrent, profils de rôles, gabarits (dont `COTHON.md`, `AGENTS.md`, ADR, spec, plan, modèle de PR, workflow de CI). Le projet les garde, les modifie et les redistribue librement avec cette notice, que cothon pose en `.cothon/NOTICE.md`. Ce qui est adapté des sources ci-dessus garde aussi leur notice. La licence du projet reste son choix : MIT par défaut s'il n'en a pas ; pour une autre licence, il remplace `LICENSE` lui-même (ADR 0034).

MIT License

Copyright (c) 2026 Amrou Ouni

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
