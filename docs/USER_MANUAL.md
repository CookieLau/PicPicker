# PicPicker User Manual / 用户手册

A practical guide to fast, keyboard-driven photo culling with **PicPicker**.

---

## 1. Getting Started / 快速上手

1. Launch **PicPicker** (`swift run` or open `dist/PicPicker.app`).
2. Press **`⌘O`** (or click **Open Folder / 打开文件夹**) and select any directory containing photos (JPEG, HEIC, PNG, TIFF, RAW).
3. PicPicker scans the folder immediately and displays your images in **Grid View (`G`)** without copying or importing files.
4. Any ratings, flags, or tags you apply are automatically saved to a lightweight `.picpicker.json` sidecar file inside that folder.

### Interface Overview

- **Top Toolbar**: Open folder, switch between **Grid (`G`)**, **Loupe (`E`)**, and **Compare (`C`)**, toggle the **Inspector (`I`)**, switch language (**EN / 中文**), and access **Tag Manager**.
- **Filter Bar**: Filter photos by **Flag** (All / Picked / Rejected / Unflagged), **Minimum Star Rating** (`All`, `≥1★`, `≥2★`, `≥3★`, `≥4★`, `5★`), and **Scene / People Tags** with **AND / OR** matching.
- **Main Viewport**: Displays thumbnails (Grid), a single zoomable photo (Loupe), or two photos side-by-side (Compare).
- **Inspector Panel (`I`)**: Shows filename, dimensions, rating, flag, assigned tags, and lazily loaded **EXIF** camera/exposure details.
- **Status Bar**: Displays total/filtered photo counts, rejected count, and a live **Memory (`phys_footprint`)** indicator.

---

## 2. Recommended 3-Pass Travel Photo Culling Workflow

When returning from a trip with 500–2,000 photos, trying to decide between `3★`, `4★`, and `5★` on the very first look slows you down. PicPicker is built around a fast **3-pass funnel**:

### Pass 1 — Rapid Triage (Reject Garbage + Mark `1★` Keepers)

**Goal**: Quickly separate obvious rejects from everything worth a second look.

1. Switch to **Loupe View (`E`)** so each shot fills the screen.
2. Keep your left hand on **`X`** and **`1`**, and your right hand on **`→`** (or enable auto-advance if preferred).
3. Move through every photo quickly (1–2 seconds per frame):
   - Press **`X`** on blurry shots, accidental shutter clicks, closed eyes, or bad exposure.
   - Press **`1`** (`1★`) on any shot that looks decent or promising.
   - Leave uncertain shots unrated or press **`0`** / press **`1`** again to clear a rating.
4. When Pass 1 is done, optionally click the **Rejected (`X`)** filter to do a 10-second sanity check, then move rejects to Trash (see Section 5).

### Pass 2 — Multi-Pass Promotion & Burst Comparison (`≥1★` → `2★` / `3★`)

**Goal**: Narrow down near-duplicates and promote your strongest frames.

1. In the Filter Bar, set the rating filter to **`≥1★`**. All unrated and rejected clutter disappears.
2. Switch to **Grid View (`G`)** to spot burst sequences or similar compositions.
3. Select two similar frames and press **`C`** to enter **Compare View**:
   - Inspect sharpness, facial expressions, and framing side by side.
   - Promote the winner to **`2★`** (good) or **`3★`** (strong contender).
   - Demote or clear weaker duplicates by pressing **`1`** again (repeat-to-clear) or **`X`** to reject.

### Pass 3 — Hero Shots & Tagging (`≥3★` → `4★` / `5★` + Scene & People Tags)

**Goal**: Pick your final portfolio/social-media hero shots and organize them by scene and people.

1. Set the rating filter to **`≥3★`**. You now have a clean shortlist of your best photos.
2. Review in **Loupe View (`E`)** and press **`Z`** to check 100% focus if needed.
3. Promote standout shots to **`4★`** (album favorites) and **`5★`** (hero shots).
4. While viewing each keeper, press your **custom single-key tag shortcuts** (e.g., `A` for *Landscape*, `S` for *Food*, `D` for *Friends*) to categorize photos in seconds.

> **Tip (Repeat-to-Clear)**: Pressing the same star key twice (e.g., pressing `3` on a `3★` photo) clears the rating back to `0`. Pressing `0` always clears the rating directly.

---

## 3. Scene & People Tags with Custom Single-Key Shortcuts

PicPicker organizes tags into two dedicated categories:

- **Scene / 场景**: e.g., *Landscape*, *Street*, *Architecture*, *Food*, *Night*, *Beach*
- **People / 人物**: e.g., *Self*, *Family*, *Friends*, *Portrait*, or specific names (*Alice*, *Bob*)

### Creating Tags & Assigning Shortcuts

1. Open the **Tag Manager** from the toolbar or sidebar.
2. Click **Add Tag**, choose **Scene** or **People**, and enter a tag name.
3. Click the **Shortcut** field next to any tag and press a single letter key (for example: `A`, `S`, `D`, `F`, `Q`, `W`, `R`, `T`).
4. Close the Tag Manager. Now, whenever a photo is selected in Grid, Loupe, or Compare view, pressing that key toggles the tag on or off immediately.

### Reserved Keys

Built-in culling keys (`0`–`5`, `P`, `X`, `U`, `G`, `E`, `C`, `I`, `Z`, `Space`, arrow keys) are reserved so custom tag shortcuts never conflict with navigation or rating.

---

## 4. Multi-Tag Filtering (AND / OR)

Once your photos are tagged, use the Filter Bar to slice your collection:

- Click one or more **Scene** / **People** tag pills to activate them.
- Toggle between **OR** and **AND** match modes:
  - **OR (Any match / 任一匹配)**: Shows photos that contain **at least one** of the selected tags (e.g., *Beach* OR *Night*).
  - **AND (All match / 全部匹配)**: Shows only photos that contain **every** selected tag (e.g., *Beach* AND *Alice*).
- Tag filters combine seamlessly with **Star Rating** and **Flag** filters—for example, `≥4★` + `Picked` + `Landscape` AND `Sunset`.

---

## 5. Safe Batch Deletion to macOS Trash

PicPicker is designed so you never lose photos by accident:

1. Throughout your culling passes, mark unwanted photos as **Rejected** with **`X`**.
2. Before deleting, click the **Rejected** filter in the Filter Bar to review all marked shots in Grid View (`G`).
   - If you changed your mind on a photo, press **`U`** (Unflag) or **`P`** (Pick) to rescue it.
3. Press **`⌘⌫`** (or click **Move Rejected to Trash / 废片移至废纸篓**).
4. Confirm the dialog showing the exact count of files to be trashed.
5. PicPicker moves those files using macOS's native Trash API (`FileManager.trashItem`). **Nothing is permanently deleted**—you can always open macOS Trash and choose **Put Back** to restore any file.

---

## 6. Keyboard Shortcut Reference / 快捷键一览

| Action / 功能 | Shortcut / 快捷键 |
| :--- | :--- |
| Open Folder / 打开文件夹 | `⌘O` |
| Grid View / 网格视图 | `G` |
| Loupe View / 单图放大视图 | `E` |
| Compare View / 双图对比视图 | `C` |
| Navigate Selection / 移动选中 | `←` `→` `↑` `↓` |
| Rate 1–5 Stars (press again to clear) / 1–5 星评级（重复清除） | `1` `2` `3` `4` `5` |
| Clear Rating / 清除星级 | `0` |
| Mark Picked / 标记入选 | `P` |
| Mark Rejected / 标记废片 | `X` |
| Clear Flag / 清除旗标 | `U` |
| Toggle 100% Zoom / Quick Preview / 缩放预览 | `Z` / `Space` |
| Toggle EXIF Inspector / 显示或隐藏信息面板 | `I` |
| Toggle Custom Scene or People Tag / 切换自定义标签 | Assigned single key |
| Move Rejected Photos to macOS Trash / 废片移至废纸篓 | `⌘⌫` |

---

## 7. FAQ / 常见问题

**Q: Does PicPicker modify my original photo files?**
No. All ratings, flags, and tags are saved in `.picpicker.json` inside the folder. Original files are untouched unless you explicitly confirm moving Rejected photos to the macOS Trash.

**Q: Can I move or back up a culled folder to an external drive?**
Yes. Because `.picpicker.json` lives inside the folder and references photos by relative filename, moving or copying the folder preserves all your culling work.

**Q: How do I switch between English and Simplified Chinese?**
Use the language switcher in the toolbar (or system locale preference). Changes take effect immediately across the interface.
