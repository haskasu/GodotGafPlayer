# Godot GAF Player — 實作計畫

- 文件版本：v1.1（2026-11-30）
- 目標：Godot 4.4+（開發/驗證：4.7.2 stable）
- 參考實作：`D:\projects\cg\Pixi\src\gafs`（TypeScript / Pixi）
- 本專案：`D:\projects\GodotGAFPlayer`（MIT）

## 1. 目標與範圍

### 1.1 目標
- 讀取 GAF v4/v5（現有素材皆 v5.9）binary config + 外部 PNG atlas
- 播放 timeline / nested timeline、sequence、frame action（dispatchEvent → signal）
- 支援 pivot / rotation / elementScale / zIndex / alpha / colorTransform / colorMatrix filter
- 支援 texture mask（現有 corpus 全部是此型）
- Runtime loader（`GafAssetLoader`）；`.gaf` import plugin 於 M5

### 1.2 非目標（本版）
- GAC 壓縮格式（Pixi 亦不支援）→ 明確錯誤
- blur / glow / dropShadow 的實際渲染（僅解析 + hook + warning）
- 9-slice 實際渲染（現有 corpus 為 0）
- timeline / textfield 型遮罩（先 warning；M6 評估 SubViewport + shader）
- GAF zip bundle 解包（先用資料夾形式）

## 2. 環境

| 項目 | 值 |
|---|---|
| Godot（編輯器） | `D:\Programs\Godot\Godot_v4.7.2-stable_win64.exe` |
| Godot（console / headless） | `D:\Programs\Godot\Godot_v4.7.2-stable_win64_console.exe` |
| 測試 | `tools\godot.cmd --headless --path . --script res://tests/run_tests.gd` |
| 開編輯器 | `D:\Programs\Godot\Godot_v4.7.2-stable_win64.exe -e --path D:\projects\GodotGAFPlayer` |

- **不需要加 PATH**：`tools/godot.cmd` 用絕對路徑；可用 `GODOT_BIN` 覆寫。

## 3. 架構

```
addons/gaf_player/
├─ core/
│  ├─ gaf_bytes.gd      # StreamPeerBuffer wrapper
│  ├─ gaf_types.gd      # enums + data classes
│  ├─ gaf_math.gd       # matrix / pivot / elementScale 計算
│  ├─ gaf_parser.gd     # header + tags (v4/v5)
│  ├─ gaf_asset.gd      # timelines, atlas, scale/csf, texture 查找
│  ├─ gaf_timeline.gd   # timeline façade
│  └─ gaf_loader.gd     # load_asset() / cache / unload
├─ nodes/
│  ├─ gaf_movie_clip.gd
│  ├─ gaf_sprite.gd
│  ├─ gaf_text_field.gd
│  └─ gaf_mask.gd
├─ filters/gaf_filter.gd
├─ shaders/gaf_color_filter.gdshader
└─ import/gaf_importer.gd   # M5
```

## 4. GAF 格式規格（摘要）

### Header
- `"FAG\0"` little-endian；`compression`（`"CAG\0"` = GAC 不支援）、`versionMajor`（≤5）、`versionMinor`、`fileLength`
- v4+：scale[]、csf[]；v<4：單一 timeline（frames/bounds/pivot）

### Tags
1/8/15 ATLAS, 2/11 MASKS, 3/10 OBJECTS, 4/12 FRAMES, 5 NAMED_PARTS, 6 SEQUENCES, 7 TEXT_FIELDS, 9 STAGE, 13 TIMELINE, 14 SOUNDS, 0 END

### Frame 規則（與 Pixi 一致）
- `FRAMES2` 有 hasChanges/hasActions；缺漏影格複製前一格
- 同 id 且 alpha == 0 → 從 frame 移除；否則取代
- instances 依 zIndex 升冪（需穩定排序）
- actions：STOP / PLAY / GOTO_AND_STOP / GOTO_AND_PLAY / DISPATCH_EVENT

### Transform
- `frameMatrix.tx *= timeline.scale`
- pivot matrix：`(1/esx, 0, 0, 1/esy, -pivot.x/esx, -pivot.y/esy)`
- `local = frameMatrix * pivotMatrix`
- 旋轉 atlas region → `draw_texture_rect_region(..., transpose=true)`，dest 寬高互換

## 5. Filters

- **colorMatrix（P0 必做）** + colorTransform → `gaf_color_filter.gdshader`（4 個 vec4 row + offset）
- `colorTransform` 7 floats → 對角 + offset；`colorMatrix` 20 floats（offset 欄位 /255）
- 套用：`GafSprite` / `GafTextField` 直接掛 material；MovieClip 層級用 CanvasGroup（M4）
- mask + filter → `FILTERS_UNDER_MASK` warning（遮罩優先）
- blur/glow/dropShadow：解析後只在 factory 記 warning（延後補 shader）

## 6. 遮罩

- texture mask：`GafMask`（Node2D）`clip_children = CLIP_CHILDREN_ONLY`
- `_draw()` 以 `draw_set_transform_matrix(mask_transform)` 畫遮罩 region（alpha 即遮罩）
- 被遮罩物件成為 wrapper 子節點；wrapper 轉為 identity
- 限制：不可嵌套 / 不可在 CanvasGroup（官方）；先 warning + 降級

## 7. API 對照

| Pixi | Godot |
|---|---|
| `GAFAsset.getGAFTimelineByLinkage` | `GafAsset.get_timeline_by_linkage` |
| `new GAFMovieClip(timeline)` | `GafMovieClip.setup(asset, timeline)` |
| `play/stop/gotoAndStop/gotoAndPlay` | `play/stop/goto_and_stop/goto_and_play` |
| `setSequence` | `set_sequence` |
| `advanceTime` | `_process`（或 `advance_time`） |
| `currentFrame/totalFrames/inPlay` | `current_frame/total_frames/is_playing` |
| events | signals `sequence_started/sequence_ended/animation_completed/frame_changed/gaf_event` |

## 8. 里程碑

| # | 內容 | 估時 | 狀態 |
|---|---|---|---|
| M0 | 骨架 / 環境 / 文件 | 0.5d | ✅ |
| M1 | parser + data model + golden tests | 0.5d | ✅ |
| M2 | atlas / GafSprite / GafMovieClip 播放 | 0.5d | ✅ |
| M3 | sequence / action / named parts / textfield | 0.2d | 🟡 音效未做 |
| M4 | colorMatrix + texture mask | 0.3d | ✅ |
| M5 | import plugin / cache / demo / docs | 0.3d | ✅ |
| M6 | blur/glow/shadow、9-slice、timeline mask、效能 | 2–4d | ⏳ |

## 9. 測試

- `tools/gen_golden.py` 產生 `tests/golden/*.json`（獨立 Python parser）
- `tests/run_tests.gd`（SceneTree）跑：parse golden 比對、播放行為、filter 參數
- corpus：repo 內 `test.gaf` / `hero.gaf` / `cover.gaf`；大檔用 `GAF_SAMPLES_DIR` 指向 `D:\projects\cg`
- 視覺比對：Playwright 跑 Pixi testbed 截圖 vs Godot 截圖（M2 後）

## 10. 風險

| 風險 | 對策 |
|---|---|
| mask 不可嵌套 / timeline mask | texture mask 先做；其餘 warning（M6） |
| 無內建 2D blur/glow | shader hook 預留；暫不渲染 |
| scale=2 atlas 大小 | 複製 Pixi 數學，截圖校正 |
| SOUNDS tag 未公開 | raw 保存，P2 再處理 |
| 大 gaf 解析 | 解析一次 + cache；必要時 Thread |
| 匯出漏 .gaf | M5 import plugin / export filter |

## 11. 決策記錄

| # | 決策 | 狀態 |
|---|---|---|
| D1 | Godot 4.4+，驗證 4.7.2 | ✅ |
| D2 | 不加 PATH，用 `tools/godot.cmd` | ✅ |
| D3 | colorMatrix 必做；其他 filter 留 hook | ✅ |
| D4 | 語言 GDScript | ✅（預設） |
| D5 | runtime addon + demo + headless tests | ✅ |


## 12. 進度紀錄（2026-11-30）

已完成：
- Godot 4.7.2 headless 測試（tools/godot.cmd，無需 PATH）
- GAF parser（v4/v5 tags、atlas、objects、frames、masks、sequences、named parts、text fields、sounds raw）
- GafAsset / GafTimeline / GafAssetLoader（cache / texture 載入 / scale + csf）
- GafMovieClip（play/stop/goto/sequence/fps/loop/skip_frames/z 序/alpha/nested timeline/signals）
- GafSprite（region / rotated / elementScale / pivot）、GafMask（texture mask）
- GafTextField（Label；字型由 `GafAsset.get_font` 依 GAF font name 解析，`GafAssetLoader.register_font` 可覆寫）
- GafFilter + colorTransform/colorMatrix shader；blur/glow/dropShadow 留 hook
- demo 場景（test/hero/cover/text）、單元測試（parse/playback/filter/external）、截圖驗證

測試結果（tools\godot.cmd --headless --path . --script res://tests/run_tests.gd）：
- parse test / hero / cover / text：PASS（與 Python reference parser 逐項比對）
- playback test / hero / mask / text（Cubic_11 字型）/ filters：PASS
- external：scale=2、text、twactor（masks + colorMatrix）：PASS
- 截圖：test.gaf + hero.gaf 正確渲染（OpenGL 3.3，NVIDIA GTX 1660 SUPER）

待辦：
- M6 blur/glow/dropShadow、9-slice、timeline mask、音效播放、效能優化
