# Fonts

All four are under the SIL Open Font License 1.1 (the `OFL.txt` beside each),
which allows bundling them with the game. Downloaded unchanged from the
official google/fonts repository (only the Nunito and Rubik files were renamed,
dropping the `[wght]` brackets). The game loads them through `scripts/client/ui_style.gd`.

| Font | Use | Source |
|---|---|---|
| Shojumaru (Astigmatic) | display: titles, buttons, Round banners, countdown, name tags | https://github.com/google/fonts/tree/main/ofl/shojumaru |
| Ma Shan Zheng | Chinese brush characters on seals; CJK fallback | https://github.com/google/fonts/tree/main/ofl/mashanzheng |
| Nunito (variable, used at weight 800) | body text: captions, help, descriptions | https://github.com/google/fonts/tree/main/ofl/nunito |
| Rubik (variable, used at weight 700) | Cyrillic and Hebrew letters for Russian and Hebrew (ADR 0018), the fallback of every face that lacks them | https://github.com/google/fonts/tree/main/ofl/rubik |

Ma Shan Zheng is simplified Chinese only: the few traditional characters the
game draws (壽 閃 飛 滾 衝) and arrow/dot symbols fall back to the system's fonts.

Shojumaru and Ma Shan Zheng have no Cyrillic or Hebrew letters and Nunito
no Hebrew, so those letters come from Rubik (Latin, Cyrillic and Hebrew).
