# Tactical fantasy production prompts

Date: 2026-10-03

Generation method: built-in `image_gen` tool. Illustrations are separate game assets without baked text, card frames or interface. Original assets are retained. The selected independent Moonlight card is deterministically resized to 512×512 with macOS `sips`, as requested; no repaint is used for resizing.

Style reference: `$artifact-template-mydeck-tactical-fantasy` / `assets/reference.png`.


## Independent Moonlight card — selected first version

Final asset: `assets/art/cards/tactical/druid_moonlit_mend_card.png` (512×512).

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-d9ccfc72-2353-48b7-978a-d508a247df96.png` (1254×1254).

Inputs: new illustration; no image inputs. Exact generation prompt:

Use case: stylized-concept. Create a NEW standalone square spell-card illustration for MyDeck, for the actual card Moonlight / Dark Moon, which can heal an ally or harm an enemy. This is a new card image, not a portrait edit. Graphic tactical fantasy art: serious hand-painted Western fantasy, restrained oil paint and expressive ink, weathered dark olive cloth, charcoal and grey-green palette with a single silver-blue luminous accent. Main subject: a close view of two believable human hands in a precise casting gesture, cupping and directing a bright crescent of moonlight around a small leafy sprig and a dark thorn-like branch. The hands, gesture, crescent silhouette and point where magic touches the sprig dominate the central composition and immediately communicate the action. Keep fingers anatomically clear. Detail hierarchy is essential: crisp, carefully drawn edges and texture ONLY at fingers, crescent and magical contact. Secondary sleeves are broad painterly masses; background is a quiet low-contrast dark grey-green ink wash with only vague softened nocturnal forms, no articulated scenery or decorative debris. Do not render every surface with equal detail. Large clear silhouettes must read inside a 72-by-60-pixel card-art window. Keep the important action in the central 75 percent, safe for slight square crop. Opaque full-bleed square art. No face portrait, no text, no lettering, no numbers, no card border, no frame, no UI, no watermark, no collage or split panels. No glossy 3D, anime, or giant particle explosion.

Final selection: the user chose this first version and requested whole-image resizing to 512×512, dropping the later large-color-block style direction. Exported with `sips --resampleWidth 512 SOURCE --out DESTINATION`; no crop or repaint. Later exploratory repaints are not bound or shipped. The high-resolution original remains in the generation directory above. The approved portrait is a separate unchanged 1254×1254 PNG, `assets/art/portraits/druid_mira_moonlight.png`, SHA256 `867e27f30336d0ef1c355ae537faa925b702bbfa58708852d1f57dcdb28b4c48`.


## battle_slam

Final asset: `assets/art/cards/tactical/battle_slam.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-cfad145a-a080-4919-9129-2e4fc2f2b85b.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A massive battle axe head and armored hands driving a powerful downward diagonal strike into a battered shield, chips and a broad ink impact arc, rusty red cloth accent. Close dynamic crop, weapon dominates, no gore.

## defensive_stance

Final asset: `assets/art/cards/tactical/defensive_stance.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-6e6febd2-c828-4c4a-aee5-4273367fea7e.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A rugged armored warrior braces behind a large plain battered steel shield, sword held ready along its side, stable triangular protective silhouette. Warm ivory negative space, dark slate shield, tiny muted bronze accents; no coat of arms or letters.

## movement

Final asset: `assets/art/cards/tactical/movement.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-2bf74e90-8429-447e-b3c3-3231c325810c.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A close low view of worn medieval leather boots striding across a few broad stone slabs, trailing cloak edge sweeping diagonally. One simple pale blue directional brushstroke reinforces forward movement. Cool slate-blue accent, clear stepping motion, no magical runes, no arrows with labels.

## background

Final asset: `assets/art/battlefields/ruined_keep_courtyard_tactical.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-b7f4ca9f-06cb-40f2-bddc-2f92c3242d75.png`

Inputs: `/Users/zhengce/projects/my_deck/mydeck/assets/art/battlefields/ruined_keep_courtyard.png`, `/Users/zhengce/.codex/skills/artifact-template-mydeck-tactical-fantasy/assets/reference.png`

Use case: style-transfer. Input 1 is the edit target: the original ruined keep courtyard battlefield. Input 2 is the approved STYLE reference only, not something to copy its interface from. Create a production battlefield background by preserving input 1's exact ruined walls, peripheral architecture, camera angle, open central play space and overall composition, but simplify small pebbles, cracks and grass noise into larger painterly shapes, reduce the black vignette, shift earth toward muted stone gray/olive green, and keep medium values with clear terrain readability. Match reference's serious hand-painted graphic tactical fantasy environment; thin controlled ink detail and matte paint. The center should be visually quiet while retaining stone pavement. Output landscape at original 3:2 aspect ratio. NO characters, NO portraits, NO hex grid, NO route lines, NO UI, NO cards, NO text, NO labels. Do not introduce new obstacles in the central play field.

## battle_charge

Final asset: `assets/art/cards/tactical/battle_charge.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-3aaa4da2-caff-40d7-9ec9-cded3a836170.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A rugged medieval warrior lunges forward in a forceful running charge, worn steel armor, faded red cloak swept backward, lowered shoulder and sword leading the motion. Side three-quarter dynamic view, broad dust strokes behind his feet, simple stone ground, no extra combatants.

## gather_momentum_whirlwind

Final asset: `assets/art/cards/tactical/gather_momentum_whirlwind.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-ef91a1ed-f50e-4dc8-b6d9-5d24dfb2ad5b.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A single armored swordsman pivots through a powerful sweeping spinning cut, blade tracing one large circular ivory ink arc across the composition, dark cloak follows the rotation. Grounded serious combat, graphic spiral motion, muted brown-red accent, minimal background. No duplicate limbs or extra weapons.

## ranger_farthest_arrow

Final asset: `assets/art/cards/tactical/ranger_farthest_arrow.png`

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-730bd84f-ea93-46a6-bbf7-563b126654b8.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A hooded elven ranger in worn muted green leather draws a longbow to full extension and sights a distant shot. Bow and taut bowstring anatomically correct, one arrow nocked, close three-quarter side composition with face, hands and bow prominent. Distant target suggested only by a tiny dark silhouette, quiet misty background.

## druid_moonlit_mend

Current role (2026-10-04): exclusively the druid portrait, `assets/art/portraits/druid_mira_moonlight.png`. The old byte-identical `assets/art/cards/tactical/druid_moonlit_mend.png` duplicate was removed during cleanup; this prompt is historical provenance, not the current Moonlight card-art binding.

Generated original: `/Users/zhengce/.codex/generated_images/01a0ebaa-4f33-7852-8b6c-2f4138c6b556/exec-1c3524da-6596-4bb8-a333-9aceecfb5166.png`

Inputs: new illustration; no image inputs.

Production game card illustration only, for MyDeck graphic tactical fantasy. Serious hand-painted western fantasy, confident ink drawing with matte painterly shapes, restrained weathered textures, readable strong silhouette at a 72 by 60 pixel crop. Square illustration composition with main subject inside central 75%; detailed enough for enlarged card but sparse background. Controlled bone/ochre/charcoal palette with limited subject-specific accent. No typography, no lettering, no numbers, no card border, no UI, no panels, no watermark. Dark fantasy mood without crushed blacks. A hooded dark-fantasy druid cups both hands around a small luminous silver crescent of moonlight above a sprig of leaves; the light wraps one wounded branch and one thorny shadow, suggesting healing and harmful aspects of lunar magic without literal diagrams. Muted sage, ink black, pale silver-blue glow, realistic hands, calm sparse night background.


## 用户选定的月光立绘副本

原始月光卡图已按用户要求逐字节复制到 `assets/art/portraits/druid_mira_moonlight.png` 作为德鲁伊角色大图，没有重画、裁图、调色或模糊。独立文件用于保护立绘版本，不随今后的卡图简化修改。

2026-10-04 明确：这张原图现在是且仅是德鲁伊头像立绘。月光卡牌绑定独立的 `assets/art/cards/tactical/druid_moonlit_mend_card.png`；清理重复源文件不会改变头像立绘或现有卡图。
