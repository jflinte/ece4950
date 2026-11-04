import json
import os
from datetime import datetime
from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor


OUTPUT = Path(
    os.environ.get(
        "CONVERSATION_OUTPUT",
        r"C:\Users\jonas\OneDrive\Documents\School\Clemson\Senior\Fall\ece4310\Assignments\8-25-2026.docx",
    )
)
HEADER_DATE = os.environ.get("CONVERSATION_HEADER_DATE", "25 August 2026")
DOCUMENT_DATE = os.environ.get("CONVERSATION_DATE", "August 25, 2026")
WORKSPACE = os.environ.get(
    "CONVERSATION_WORKSPACE",
    r"C:\Users\jonas\OneDrive\Documents\School\Clemson\Senior\Fall\ece4310",
)
SUBTITLE = os.environ.get(
    "CONVERSATION_SUBTITLE",
    "Webcam histogram and interactive image-processing UI",
)
IMAGE_DIRECTORY = Path(
    os.environ.get("CONVERSATION_IMAGE_DIRECTORY", str(OUTPUT.parent.parent / "images"))
)
IMAGE_DATE = os.environ.get("CONVERSATION_IMAGE_DATE")


TRANSCRIPT = [
    ("USER", r'''<recommended_plugins>
Here is a list of plugins that are available but not installed.

- GitHub (github@openai-curated-remote)
- Google Calendar (google-calendar@openai-curated-remote)
- Google Drive (google-drive@openai-curated-remote)
- Outlook Calendar (outlook-calendar@openai-curated-remote)
- Outlook Email (outlook-email@openai-curated-remote)
</recommended_plugins><environment_context>
  <current_date>2026-08-25</current_date>
  <timezone>America/New_York</timezone>
  <filesystem><workspace_roots><root>C:\Users\jonas\OneDrive\Documents\School\Clemson\Senior\Fall\ece4310</root></workspace_roots></filesystem>
</environment_context>'''),
    ("USER", r'''Using "C:\Users\jonas\OneDrive\Documents\School\Clemson\Senior\Fall\ece4310\web-cam-test.py" as a reference, directly edit "C:\Users\jonas\OneDrive\Documents\School\Clemson\Senior\Fall\ece4310\histogram.py" to display a histogram of the rgb data in a subwindow with the webcam.'''),
    ("ASSISTANT", r'''I’m using the required workflow skills for this code change: first I’ll inspect the project and the two Python files, then I’ll implement and run a focused check to verify the webcam subwindow and RGB histogram behavior.'''),
    ("ASSISTANT", r'''The brainstorming workflow requires a brief design checkpoint before editing. I’ll first inspect the reference, target, and repository state so the proposed change matches the existing style.'''),
    ("ASSISTANT", r'''I found an existing project design for this exact feature: render a 256-bin B/G/R histogram from each BGR frame and place it immediately to the right of the live webcam image in one OpenCV display window, with `q` to exit and guaranteed camera/window cleanup.

There are three possible layouts:

1. Side-by-side in one window (recommended): stable “subwindow” effect without OS-specific window positioning.
2. A separate OpenCV histogram window: simpler composition, but two independently positioned windows.
3. Overlay the histogram on the webcam: compact, but obscures camera content.

I recommend option 1 and will keep the target limited to `histogram.py`, following `web-cam-test.py`’s capture/error/cleanup structure. The renderer will remain a separate function so it can be syntax-checked and tested without requiring a camera. Does this design look right?'''),
    ("ASSISTANT", r'''I’m ready to implement the recommended side-by-side RGB histogram layout in `histogram.py`. Please confirm the design above so I can proceed.'''),
    ("USER", "proceed"),
    ("ASSISTANT", r'''Design approved. I’m moving into implementation with the existing project plan: I’ll add a small testable renderer, verify it fails before the implementation, then edit `histogram.py`, run the tests and syntax check, and report the exact verification results.'''),
    ("ASSISTANT", r'''I’m using the writing-plans skill to follow the repository’s existing implementation plan, and I’ll execute it inline in this session. The plan already covers the renderer, side-by-side composition, tests, syntax verification, and webcam cleanup.'''),
    ("ASSISTANT", r'''I’m using the executing-plans skill to implement this plan. I reviewed it and found no blocking gaps; I’ll keep the requested change in the current workspace and won’t create a separate branch or commit unless you ask. I’ll now start with the failing tests required by the TDD workflow.'''),
    ("ASSISTANT", r'''The first test run was blocked before Python started because `uv` could not access its cache outside the workspace (`Access is denied`). I’m rerunning the same red test with the required elevated permission so the dependency runner can initialize normally.'''),
    ("ASSISTANT", r'''The red test is correct: all three behaviors fail because `histogram.py` is still empty. I’m now adding the minimal renderer and webcam loop described in the approved design.'''),
    ("ASSISTANT", r'''The first green attempt exposed a real OpenCV compatibility issue: this installed version returns `calcHist` as a 1-D array, while the planned code assumed a 2-D `(256, 1)` shape. I’m switching to the required systematic-debugging workflow, then I’ll make the smallest shape-agnostic fix and rerun the same tests.'''),
    ("ASSISTANT", r'''Root cause confirmed: OpenCV 5.0.0 in this environment returns histogram data with shape `(256,)`, so indexing it as `(256, 1)` causes the failure. The minimal compatible change is to flatten the result before building the curve coordinates.'''),
    ("ASSISTANT", r'''The shape fix resolved two tests, but the color test now reveals a second compatibility detail: anti-aliased one-pixel curves may contain only blended colors, so exact `(255,0,0)`, `(0,255,0)`, and `(0,0,255)` pixels are not guaranteed. I’m checking the rendered pixel values before changing the drawing mode.'''),
    ("ASSISTANT", r'''The diagnostic confirms the root cause and hypothesis: `cv2.LINE_8` produces exact channel-color pixels, while `cv2.LINE_AA` blends every line pixel. I’m applying that one-line drawing-mode change, then I’ll rerun the full suite and syntax check.'''),
    ("ASSISTANT", r'''Implementation and verification are complete in the workspace: the full test suite passes, syntax compilation passes, and `git diff --check` reports no whitespace errors. I’m doing the required final development-branch handoff check now; no commit or branch integration will be performed unless requested.'''),
    ("ASSISTANT", r'''Implemented the live webcam RGB histogram in [histogram.py](C:/Users/jonas/OneDrive/Documents/School/Clemson/Senior/Fall/ece4310/histogram.py).

- Webcam feed and histogram display side-by-side.
- Blue, green, and red channel curves update per frame.
- Press `q` to exit.
- Camera and windows are cleaned up safely.

Verification: 3 tests passed and syntax compilation succeeded. Tests are in [tests/test_histogram.py](C:/Users/jonas/OneDrive/Documents/School/Clemson/Senior/Fall/ece4310/tests/test_histogram.py).'''),
    ("USER", r'''A window should display the captured video stream with a histogram underneath it.

Additionally, a user should have the following options using a simple ui with selectable options

Have ui allow user to select

- RGB (def)
- Grayscale

Have ui allow user to add noise from

- None (def)
- salt and pepper
- gaussian
- poisson

Have ui to allow user to select filtration method from

- None (def)
- gaussian
- mode
- mean
- median

Ask clarifying questions'''),
    ("ASSISTANT", "Should the simple UI use OpenCV trackbars/drop-down-style selectors in the same window, or separate keyboard shortcuts for choosing RGB/grayscale, noise, and filtration options?"),
    ("USER", "drop-down-style"),
    ("ASSISTANT", "OpenCV does not provide native drop-down widgets. Is a clickable menu-style selector acceptable—for example, clicking “Noise: None” opens a list of available noise options?"),
    ("USER", "That is acceptable. "),
    ("ASSISTANT", "Should the selected mode apply in this order for every frame: color mode (RGB or grayscale) → noise → filtration → display video and histogram?"),
    ("USER", "yes"),
    ("ASSISTANT", "Where should the clickable selectors appear: below the histogram in the same window, or in a separate control window?"),
    ("USER", "Same window if possible"),
    ("ASSISTANT", "For RGB mode, should the histogram show three separate color curves (red, green, and blue), and for grayscale mode show one intensity curve?"),
    ("USER", "Yes"),
    ("ASSISTANT", "Should noise intensity and filter kernel size use fixed sensible defaults, or should the UI provide controls for adjusting them?"),
    ("USER", "use reasonable defaults"),
    ("ASSISTANT", "For the RGB option, should the video display normal color as captured, with OpenCV handling its internal BGR representation?"),
    ("USER", "Yes"),
    ("ASSISTANT", "Should the histogram represent the final processed video frame after noise and filtration, rather than the original captured frame?"),
    ("USER", "Yes"),
    ("ASSISTANT", r'''I have enough clarification. Proposed design:

- One OpenCV window with:
  - Processed video at the top.
  - Final-frame histogram underneath.
  - Three clickable drop-down-style selectors below the histogram:
    - Display: RGB / Grayscale
    - Noise: None / Salt & Pepper / Gaussian / Poisson
    - Filter: None / Gaussian / Mode / Mean / Median
- Processing order per frame:
  `color mode → noise → filter → display and histogram`
- RGB shows separate red, green, and blue curves; grayscale shows one intensity curve.
- Reasonable fixed defaults:
  - Noise levels: modest visible distortion.
  - Filters: 5×5 kernels.
- Mouse interaction opens a drawn option list in the same OpenCV window.
- `q` exits, matching the reference script.

I recommend implementing the controls as custom-drawn OpenCV menus because native OpenCV drop-down widgets are unavailable. Does this design look right?'''),
    ("USER", "Yes. Additionally allow user to press button to save screenshot of window (video+histogram)"),
    ("ASSISTANT", "For the screenshot button, should each click save a timestamped PNG file (for example, `screenshot_2026-08-25_143012.png`) in the project directory?"),
    ("USER", "Yes. "),
    ("ASSISTANT", r'''The design is now fully specified, including the timestamped screenshot button. I’m documenting the approved design before implementation as required, then I’ll pause for your review of the spec before editing code.'''),
    ("ASSISTANT", r'''The requested output file already exists, so I’ll replace it with the full transcript. I’m formatting it as a readable conversation archive with speaker labels, preserved Markdown/code text, and page headers/footers.'''),
    ("ASSISTANT", r'''The detailed spec is written at:

[2026-08-25-interactive-webcam-processing-design.md](C:/Users/jonas/OneDrive/Documents/School/Clemson/Senior/Fall/ece4310/docs/superpowers/specs/2026-08-25-interactive-webcam-processing-design.md)

It includes the same-window dropdown menus, processing order, default parameters, histogram behavior, and timestamped screenshot button.

I couldn’t commit the spec because the workspace’s `.git` directory is read-only. Please review the spec and let me know if you want any changes before implementation.'''),
    ("USER", "proceed"),
    ("ASSISTANT", r'''I’m proceeding with the approved design. I’ll first record the implementation plan, then use test-first checks for the processing pipeline, dropdown hit-testing, layout, and screenshot saving before updating `histogram.py`.'''),
    ("ASSISTANT", r'''The failing tests are in place and fail for the expected missing-helper reasons. I’m implementing the processing pipeline, custom dropdown hit-testing, underneath histogram layout, and timestamped screenshot saving now.'''),
    ("ASSISTANT", r'''The new nine-test suite passes. I’m making two small usability corrections before final verification: the active dropdown choice will be highlighted correctly, and screenshots will always save beside `histogram.py` (the project directory), even if the script is launched from another directory.'''),
    ("ASSISTANT", r'''Final verification is clean: all 9 tests pass, syntax compilation succeeds, and `git diff --check` reports no whitespace errors. I’m doing one last direct exercise of every selectable noise/filter combination on a small synthetic frame, then I’ll hand off the edited file.'''),
    ("ASSISTANT", r'''Implemented in [histogram.py](C:/Users/jonas/OneDrive/Documents/School/Clemson/Senior/Fall/ece4310/histogram.py).

Features:

- Video displayed above its histogram.
- Same-window clickable dropdown menus for RGB/grayscale, noise, and filters.
- Processing order: mode → noise → filter → display/histogram.
- Timestamped screenshot button saves full window PNGs beside `histogram.py`.
- `q` exits safely.

Verification: 9 tests passed, syntax compilation passed, and all 20 noise/filter combinations executed successfully. Run with:

```powershell
uv run python histogram.py
```'''),
    ("USER", "Buttons are out of frame. Move to right side of screen rather than below histogram"),
    ("ASSISTANT", "I’ll update the layout so the video and histogram remain stacked on the left, while the dropdowns and screenshot button occupy a vertical control panel on the right. I’ll adjust the layout test first, then update the composition and verify the controls no longer increase the window height."),
    ("ASSISTANT", "The current layout confirms the issue: the controls are still appended with `vstack`, so they necessarily extend the window below the histogram. I’m adding a regression test that requires a right-side panel with the same height as the video-plus-histogram area."),
    ("ASSISTANT", "The right-side layout tests now pass: the controls occupy a fixed-width panel beside the stacked video/histogram, and dropdown clicks still work. I’m updating the design notes to match the new layout, then I’ll run the complete verification suite."),
    ("ASSISTANT", r'''Updated [histogram.py](C:/Users/jonas/OneDrive/Documents/School/Clemson/Senior/Fall/ece4310/histogram.py):

- Video and histogram remain stacked on the left.
- Dropdowns and screenshot button now appear in a fixed panel on the right.
- Mouse interaction coordinates were updated accordingly.

Verification: 10 tests passed and syntax compilation succeeded.'''),
    ("USER", r'''Put this entire conversation in C:\Users\jonas\OneDrive\Documents\School\Clemson\Senior\Fall\ece4310\Assignments\8-25-2026.docx'''),
]

if transcript_file := os.environ.get("CONVERSATION_TRANSCRIPT_FILE"):
    with Path(transcript_file).open(encoding="utf-8") as transcript_stream:
        TRANSCRIPT = [tuple(item) for item in json.load(transcript_stream)]


def set_cell_shading(cell, fill):
    tc_pr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:fill"), fill)
    tc_pr.append(shd)


def set_run_font(run, name="Calibri", size=10.5, color="222222", bold=None, italic=None):
    run.font.name = name
    run._element.get_or_add_rPr().rFonts.set(qn("w:ascii"), name)
    run._element.get_or_add_rPr().rFonts.set(qn("w:hAnsi"), name)
    run.font.size = Pt(size)
    run.font.color.rgb = RGBColor.from_string(color)
    if bold is not None:
        run.bold = bold
    if italic is not None:
        run.italic = italic


def add_message(doc, role, content, index):
    label = doc.add_paragraph()
    label.paragraph_format.space_before = Pt(10 if index else 2)
    label.paragraph_format.space_after = Pt(3)
    label.paragraph_format.keep_with_next = True
    label_run = label.add_run(f"{role}  •  message {index + 1}")
    set_run_font(label_run, size=9, color="2E74B5" if role == "ASSISTANT" else "7A5A00", bold=True)

    blocks = content.split("\n\n")
    for block in blocks:
        is_code = block.strip().startswith("```")
        paragraph = doc.add_paragraph()
        paragraph.paragraph_format.space_before = Pt(0)
        paragraph.paragraph_format.space_after = Pt(5)
        paragraph.paragraph_format.line_spacing = 1.08
        if is_code:
            paragraph.paragraph_format.left_indent = Inches(0.18)
            paragraph.paragraph_format.right_indent = Inches(0.18)
            paragraph.paragraph_format.space_before = Pt(2)
            paragraph.paragraph_format.space_after = Pt(7)
        lines = block.splitlines() or [""]
        for line_index, line in enumerate(lines):
            clean_line = "".join(ch for ch in line if ch in ("\t", "\n", "\r") or (ord(ch) >= 32 and ord(ch) != 127))
            if line_index:
                paragraph.add_run().add_break()
            run = paragraph.add_run(clean_line)
            if is_code:
                set_run_font(run, name="Consolas", size=8.5, color="333333")
            else:
                set_run_font(run)


def add_metrics_table(doc, data: list[tuple[str, str]]):
    table = doc.add_table(rows=len(data) + 1, cols=2)
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    table.autofit = False

    col_widths = (Inches(2.5), Inches(4.0))

    hdr_cells = table.rows[0].cells
    hdr_cells[0].text = "Metric / Parameter"
    hdr_cells[1].text = "Value"
    for idx, cell in enumerate(hdr_cells):
        cell.width = col_widths[idx]
        set_cell_shading(cell, "2E74B5")
        for p in cell.paragraphs:
            p.paragraph_format.space_before = Pt(3)
            p.paragraph_format.space_after = Pt(3)
            for r in p.runs:
                set_run_font(r, size=9.5, color="FFFFFF", bold=True)

    for i, (k, v) in enumerate(data, start=1):
        row_cells = table.rows[i].cells
        row_cells[0].text = k
        row_cells[1].text = v
        bg_color = "F2F5F9" if i % 2 == 1 else "FFFFFF"
        for idx, cell in enumerate(row_cells):
            cell.width = col_widths[idx]
            set_cell_shading(cell, bg_color)
            for p in cell.paragraphs:
                p.paragraph_format.space_before = Pt(3)
                p.paragraph_format.space_after = Pt(3)
                for r in p.runs:
                    set_run_font(r, size=9.5, color="222222", bold=(idx == 0))

    p_spacer = doc.add_paragraph()
    p_spacer.paragraph_format.space_before = Pt(2)
    p_spacer.paragraph_format.space_after = Pt(4)


def add_callout(doc, title: str, text: str):
    p = doc.add_paragraph()
    p.paragraph_format.left_indent = Inches(0.2)
    p.paragraph_format.right_indent = Inches(0.2)
    p.paragraph_format.space_before = Pt(4)
    p.paragraph_format.space_after = Pt(8)
    p_pr = p._p.get_or_add_pPr()
    p_bdr = OxmlElement("w:pBdr")
    left_bdr = OxmlElement("w:left")
    left_bdr.set(qn("w:val"), "single")
    left_bdr.set(qn("w:sz"), "24")
    left_bdr.set(qn("w:space"), "8")
    left_bdr.set(qn("w:color"), "2E74B5")
    p_bdr.append(left_bdr)
    p_pr.append(p_bdr)

    t_run = p.add_run(f"{title}: ")
    set_run_font(t_run, size=9.5, color="0B2545", bold=True)
    body_run = p.add_run(text)
    set_run_font(body_run, size=9.5, color="444444", italic=True)


def get_appendix_images():
    search_dirs = [IMAGE_DIRECTORY]
    pose_dir = Path(WORKSPACE) / "topics" / "16_pose"
    if pose_dir.is_dir() and pose_dir not in search_dirs:
        search_dirs.append(pose_dir)

    images = []
    seen = set()
    for directory in search_dirs:
        if not directory.is_dir():
            continue
        for path in sorted(directory.iterdir()):
            if path.suffix.lower() not in {".png", ".jpg", ".jpeg"}:
                continue
            if IMAGE_DATE:
                modified_date = datetime.fromtimestamp(path.stat().st_mtime).date().isoformat()
                if modified_date != IMAGE_DATE:
                    continue
            if path.resolve() not in seen:
                seen.add(path.resolve())
                images.append(path)
    return images


def add_image_appendix(doc):
    notes_file = Path(WORKSPACE) / "topics" / "16_pose" / "notes.md"
    images = get_appendix_images()

    if images or (IMAGE_DATE == "2026-10-27" and notes_file.is_file()):
        doc.add_page_break()
        heading = doc.add_paragraph()
        heading.paragraph_format.space_after = Pt(12)
        title_text = "Image & Notes Appendix: Topic 16 - Pose, Hand & Face Tracking" if (IMAGE_DATE == "2026-10-27") else "Image Appendix"
        heading_run = heading.add_run(title_text)
        set_run_font(heading_run, size=18, color="0B2545", bold=True)

        if IMAGE_DATE == "2026-10-27" and notes_file.is_file():
            notes_text = notes_file.read_text(encoding="utf-8").strip()
            if notes_text:
                add_callout(doc, "Student Notes & Observations (notes.md)", notes_text)

        for index, image_path in enumerate(images):
            if index or (IMAGE_DATE == "2026-10-27" and notes_file.is_file()):
                doc.add_page_break()
            picture = doc.add_picture(str(image_path), width=Inches(6.5))
            picture.alignment = WD_ALIGN_PARAGRAPH.CENTER
            caption = doc.add_paragraph()
            caption.alignment = WD_ALIGN_PARAGRAPH.CENTER
            caption.paragraph_format.space_before = Pt(6)
            caption_run = caption.add_run(f"Figure {index + 1}: {image_path.name}")
            set_run_font(caption_run, size=9, color="5B6470", italic=True)
        return

    seg_dir = Path(WORKSPACE) / "topics" / "13_segmentation"
    if "13_segmentation" in str(IMAGE_DIRECTORY):
        add_segmentation_appendix(doc, seg_dir)
        return

    tl_readme = Path(WORKSPACE) / "topics" / "12_transfer_learning" / "README.md"
    if "12_transfer_learning" in str(IMAGE_DIRECTORY) and tl_readme.is_file():
        add_transfer_learning_appendix(doc, tl_readme)
        return


def add_segmentation_appendix(doc, seg_dir: Path):
    doc.add_page_break()
    main_heading = doc.add_paragraph()
    main_heading.paragraph_format.space_before = Pt(6)
    main_heading.paragraph_format.space_after = Pt(12)
    main_run = main_heading.add_run("Image Appendix: Topic 13 — Object Instance Segmentation")
    set_run_font(main_run, size=18, color="0B2545", bold=True)

    overview_p = doc.add_paragraph()
    overview_p.paragraph_format.space_after = Pt(10)
    overview_run = overview_p.add_run(
        "This appendix documents the object instance segmentation experiments on the Where's Waldo puzzle image "
        "('wheres_waldo.jpg'), comparing local YOLO26 Nano ONNX Runtime instance segmentation against Meta's "
        "Segment Anything Model 2 (SAM2), along with student workflow observations on video conversion and interactive model upload."
    )
    set_run_font(overview_run, size=10, color="4B5563")

    seg_metrics = [
        ("Task", "Object Instance Segmentation (Bounding Boxes + Pixel-Level Masks)"),
        ("Input Image", "wheres_waldo.jpg (2048 x 1279 pixels)"),
        ("Local Detection & Segmentation", "YOLO26 Nano Segmentor (yolo26n-seg.onnx)"),
        ("Inference Framework", "OpenCV + ONNX Runtime (CPUExecutionProvider)"),
        ("Inference Time", "~1.30s (CPU, full native dynamic resolution)"),
        ("Total Objects Segmented (YOLO26)", "60 objects (59 persons, 1 car)"),
        ("Confidence Range", "0.20 - 0.58"),
        ("Interactive Model Evaluated", "Meta Segment Anything Model 2 (SAM2 web demonstration)"),
        ("SAM2 Segmentation Results", "sam2_wheres_waldo_easy.png & sam2_wheres_waldo_hard.png"),
    ]
    add_metrics_table(doc, seg_metrics)

    add_callout(
        doc,
        "Student Reflection & Experienced Difficulties",
        "The only experienced difficulty was uploading images to SAM. The SAM2 web interface expects video uploads "
        "rather than static image formats. To bypass this restriction, 'wheres_waldo.jpg' was converted into a 1-frame MP4 video "
        "('wheres_waldo.mp4') via an OpenCV script ('convert_to_video.py') in an inefficient manner. Once formatted as a video, "
        "SAM2 accepted the input and generated interactive segmentations across easy and hard prompt configurations. Concurrently, "
        "local YOLO26 instance segmentation was implemented using pure OpenCV and ONNX Runtime to segment objects directly from "
        "the native image without requiring video container workarounds."
    )

    images = [
        (seg_dir / "wheres_waldo.jpg", "Figure 1: Original Where's Waldo Input Image (wheres_waldo.jpg, 2048 x 1279)"),
        (seg_dir / "output_wheres_waldo.jpg", "Figure 2: YOLO26 Instance Segmentation Output — Bounding Boxes, Class Labels, Confidence Scores & Pixel-Level Mask Overlays (60 objects detected)"),
        (seg_dir / "sam2_wheres_waldo_easy.png", "Figure 3: SAM2 Segmentation Result — Easy Prompt Mode (sam2_wheres_waldo_easy.png)"),
        (seg_dir / "sam2_wheres_waldo_hard.png", "Figure 4: SAM2 Segmentation Result — Hard Prompt Mode (sam2_wheres_waldo_hard.png)"),
    ]

    for img_path, caption_text in images:
        if img_path.is_file():
            doc.add_page_break()
            pic = doc.add_picture(str(img_path), width=Inches(6.5))
            pic.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap = doc.add_paragraph()
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.paragraph_format.space_before = Pt(6)
            cap.paragraph_format.space_after = Pt(12)
            c_run = cap.add_run(caption_text)
            set_run_font(c_run, size=9, color="5B6470", italic=True)


def add_transfer_learning_appendix(doc, readme_path: Path):
    doc.add_page_break()
    main_heading = doc.add_paragraph()
    main_heading.paragraph_format.space_before = Pt(6)
    main_heading.paragraph_format.space_after = Pt(12)
    main_run = main_heading.add_run("Image Appendix: Transfer Learning Models & Evaluation")
    set_run_font(main_run, size=18, color="0B2545", bold=True)

    overview_p = doc.add_paragraph()
    overview_p.paragraph_format.space_after = Pt(10)
    overview_run = overview_p.add_run(
        "This appendix documents the experimental transfer learning runs on the Chess and Safety datasets, "
        "including evaluation metrics, performance analysis, curves, confusion matrices, and interactive GUI comparison cards."
    )
    set_run_font(overview_run, size=10, color="4B5563")

    ws = Path(WORKSPACE)
    chess_dir = ws / "topics" / "12_transfer_learning" / "chess" / "runs" / "yolo26n_chess"
    safety_dir = ws / "topics" / "12_transfer_learning" / "safety" / "runs" / "yolo26n_safety-3"
    eval_chess_dir = ws / "topics" / "12_transfer_learning" / "eval_output" / "test_chess"

    # --- Section 1: Chess Model ---
    s1 = doc.add_paragraph()
    s1.paragraph_format.space_before = Pt(14)
    s1.paragraph_format.space_after = Pt(6)
    s1_run = s1.add_run("1. Chess Dataset Model Evaluation (yolo26n_chess)")
    set_run_font(s1_run, size=14, color="0B2545", bold=True)

    chess_metrics = [
        ("Dataset", "Chess Pieces (13 classes)"),
        ("Model Checkpoint", "yolo26n_chess (weights/best.pt)"),
        ("Training Epochs", "32 epochs"),
        ("mAP50 Accuracy", "0.5264 (52.64%)"),
        ("mAP50-95 Accuracy", "0.3807 (38.07%)"),
        ("Best Performing Class", "Black Pawn or Black King (from PR & F1 curves)"),
        ("Worst Performing Class", "White Queen"),
    ]
    add_metrics_table(doc, chess_metrics)

    add_callout(
        doc,
        "Observations & Class Confusion Notes",
        "Several classes performed poorly, including white rook being predicted as white king, "
        "white queen being predicted, oddly, as black king (same with black knight, which makes more sense), "
        "and the black bishop being predicted as black queen. Overall, it performed relatively poorly, "
        "although this is to be expected, given that it was only trained with 32 epochs."
    )

    chess_images = [
        (chess_dir / "val_batch0_labels.jpg", "Figure 1: Chess Validation Batch 0 — Ground Truth Labels"),
        (chess_dir / "val_batch0_pred.jpg", "Figure 2: Chess Validation Batch 0 — Model Predictions"),
        (chess_dir / "BoxF1_curve.png", "Figure 3: Chess Box F1-Confidence Curve (All 13 Classes)"),
        (chess_dir / "BoxPR_curve.png", "Figure 4: Chess Precision-Recall Curve (All 13 Classes)"),
        (chess_dir / "BoxP_curve.png", "Figure 5: Chess Precision-Confidence Curve"),
        (chess_dir / "BoxR_curve.png", "Figure 6: Chess Recall-Confidence Curve"),
        (chess_dir / "confusion_matrix_normalized.png", "Figure 7: Chess Normalized Confusion Matrix"),
    ]

    for img_path, caption_text in chess_images:
        if img_path.is_file():
            doc.add_page_break()
            pic = doc.add_picture(str(img_path), width=Inches(6.2))
            pic.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap = doc.add_paragraph()
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.paragraph_format.space_before = Pt(6)
            cap.paragraph_format.space_after = Pt(12)
            c_run = cap.add_run(caption_text)
            set_run_font(c_run, size=9, color="5B6470", italic=True)

    # --- Section 2: Safety 3 Model ---
    doc.add_page_break()
    s2 = doc.add_paragraph()
    s2.paragraph_format.space_before = Pt(14)
    s2.paragraph_format.space_after = Pt(6)
    s2_run = s2.add_run("2. Safety Gear Dataset Model Evaluation (yolo26n_safety-3)")
    set_run_font(s2_run, size=14, color="0B2545", bold=True)

    safety_metrics = [
        ("Dataset", "Construction Site Safety (4 classes: helmet, no_helmet, wear, no_wear)"),
        ("Model Checkpoint", "yolo26n_safety-3 (weights/best.pt)"),
        ("Training Epochs", "32 epochs"),
        ("mAP50 Accuracy", "0.5109 (51.09%)"),
        ("mAP50-95 Accuracy", "0.2834 (28.34%)"),
        ("Best Performing Class", "Helmet"),
        ("Worst Performing Class", "No_helmet"),
    ]
    add_metrics_table(doc, safety_metrics)

    add_callout(
        doc,
        "Observations & Class Performance Notes",
        "The model demonstrates strong detection on workers wearing helmets and protective vests. "
        "The worst-performing class is 'no_helmet', primarily due to smaller scale, class imbalance, and background clutter. "
        "Box PR curves show precision remains high (>80%) at moderate confidence thresholds for helmet detection."
    )

    safety_images = [
        (safety_dir / "val_batch0_labels.jpg", "Figure 8: Safety Validation Batch 0 — Ground Truth Labels"),
        (safety_dir / "val_batch0_pred.jpg", "Figure 9: Safety Validation Batch 0 — Model Predictions"),
        (safety_dir / "BoxF1_curve.png", "Figure 10: Safety Box F1-Confidence Curve (All Classes)"),
        (safety_dir / "BoxPR_curve.png", "Figure 11: Safety Precision-Recall Curve (All Classes)"),
        (safety_dir / "BoxP_curve.png", "Figure 12: Safety Precision-Confidence Curve"),
        (safety_dir / "BoxR_curve.png", "Figure 13: Safety Recall-Confidence Curve"),
        (safety_dir / "confusion_matrix_normalized.png", "Figure 14: Safety Normalized Confusion Matrix"),
    ]

    for img_path, caption_text in safety_images:
        if img_path.is_file():
            doc.add_page_break()
            pic = doc.add_picture(str(img_path), width=Inches(6.2))
            pic.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap = doc.add_paragraph()
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.paragraph_format.space_before = Pt(6)
            cap.paragraph_format.space_after = Pt(12)
            c_run = cap.add_run(caption_text)
            set_run_font(c_run, size=9, color="5B6470", italic=True)

    # --- Section 3: Headless Evaluation Cards ---
    doc.add_page_break()
    s3 = doc.add_paragraph()
    s3.paragraph_format.space_before = Pt(14)
    s3.paragraph_format.space_after = Pt(6)
    s3_run = s3.add_run("3. Interactive Evaluation Program Comparison Cards")
    set_run_font(s3_run, size=14, color="0B2545", bold=True)

    add_callout(
        doc,
        "Ground Truth vs Detection Comparison Tool",
        "Comparison cards generated by `eval_gui.py` demonstrating side-by-side ground truth vs. model predictions. "
        "Detections are evaluated via greedy bipartite IoU matching at 0.50 threshold, distinguishing True Positives (green borders with IoU), "
        "False Positives / Confusions (coral red borders), and Missed Targets (orange dashed borders), alongside per-image precision, recall, and F1 KPIs."
    )

    eval_cards = [
        (
            eval_chess_dir / "headless_chess_0b2252c93c53e1b2e61d485b22328e2e_jpg.rf.78aea9d88ee5694eb75e7f05569e112a.png",
            "Figure 15: Evaluation GUI Comparison Card — Chess Sample 0b2252c9 (Ground Truth vs Model Predictions)",
        ),
        (
            eval_chess_dir / "headless_chess_05ad7223827a29a8283f6c4b2490f52f_jpg.rf.5fb70e6e53b997c3015533194ea8e033.png",
            "Figure 16: Evaluation GUI Comparison Card — Chess Sample 05ad7223 (Ground Truth vs Model Predictions)",
        ),
    ]

    for img_path, caption_text in eval_cards:
        if img_path.is_file():
            doc.add_page_break()
            pic = doc.add_picture(str(img_path), width=Inches(6.5))
            pic.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap = doc.add_paragraph()
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.paragraph_format.space_before = Pt(6)
            cap.paragraph_format.space_after = Pt(12)
            c_run = cap.add_run(caption_text)
            set_run_font(c_run, size=9, color="5B6470", italic=True)


def build_document():
    doc = Document()
    section = doc.sections[0]
    section.top_margin = Inches(0.75)
    section.bottom_margin = Inches(0.75)
    section.left_margin = Inches(0.85)
    section.right_margin = Inches(0.85)
    section.header_distance = Inches(0.35)
    section.footer_distance = Inches(0.35)

    normal = doc.styles["Normal"]
    normal.font.name = "Calibri"
    normal._element.rPr.rFonts.set(qn("w:ascii"), "Calibri")
    normal._element.rPr.rFonts.set(qn("w:hAnsi"), "Calibri")
    normal.font.size = Pt(10.5)
    normal.paragraph_format.space_after = Pt(5)
    normal.paragraph_format.line_spacing = 1.08

    header = section.header.paragraphs[0]
    header.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    header_run = header.add_run(f"Conversation Transcript  |  {HEADER_DATE}")
    set_run_font(header_run, size=8.5, color="6B7280")

    footer = section.footer.paragraphs[0]
    footer.alignment = WD_ALIGN_PARAGRAPH.CENTER
    footer_run = footer.add_run("ECE 4310 workspace conversation")
    set_run_font(footer_run, size=8, color="6B7280")

    title = doc.add_paragraph()
    title.paragraph_format.space_before = Pt(4)
    title.paragraph_format.space_after = Pt(4)
    title_run = title.add_run("Conversation Transcript")
    set_run_font(title_run, size=24, color="0B2545", bold=True)

    subtitle = doc.add_paragraph()
    subtitle.paragraph_format.space_after = Pt(12)
    subtitle_run = subtitle.add_run(SUBTITLE)
    set_run_font(subtitle_run, size=12.5, color="4B5563", italic=True)

    meta = doc.add_paragraph()
    meta.paragraph_format.space_after = Pt(14)
    meta_run = meta.add_run(
        f"Date: {DOCUMENT_DATE}\n"
        f"Workspace: {WORKSPACE}\n"
        "Scope: User and assistant-visible messages in chronological order"
    )
    set_run_font(meta_run, size=9, color="5B6470")

    rule = doc.add_paragraph()
    rule.paragraph_format.space_after = Pt(12)
    p_pr = rule._p.get_or_add_pPr()
    p_bdr = OxmlElement("w:pBdr")
    bottom = OxmlElement("w:bottom")
    bottom.set(qn("w:val"), "single")
    bottom.set(qn("w:sz"), "8")
    bottom.set(qn("w:space"), "1")
    bottom.set(qn("w:color"), "2E74B5")
    p_bdr.append(bottom)
    p_pr.append(p_bdr)

    for index, (role, content) in enumerate(TRANSCRIPT):
        add_message(doc, role, content, index)

    add_image_appendix(doc)

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(OUTPUT)


if __name__ == "__main__":
    build_document()
