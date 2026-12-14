# Bundled fonts

All fonts are bundled so Porta never fetches fonts from `fonts.gstatic.com`
(the web demo must work offline, PRD §12).

| File | Family | Covers | Source | Licence |
|---|---|---|---|---|
| `Roboto-Regular.ttf`, `Roboto-Medium.ttf` | Roboto | Latin | Flutter engine `txt/third_party/fonts` | Apache 2.0 |
| `NotoSansHebrew-Regular.ttf`, `NotoSansHebrew-Bold.ttf` | NotoSansHebrew | Hebrew (and niqqud) | Google Noto Fonts (`fonts-noto-core` 20201225) | SIL OFL 1.1 |
| `NotoSansSymbols2-Subset.ttf` | NotoSansSymbols2 | only U+2726 ✦ (the "parser filled this field" marker) | subset of Noto Sans Symbols 2 | SIL OFL 1.1 |

The theme (`lib/core/theme/app_theme.dart`) sets Roboto as the font and the
other two as fallbacks. Add a font here when new glyphs are needed.
