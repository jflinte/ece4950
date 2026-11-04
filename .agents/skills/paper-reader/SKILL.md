---
name: paper-reader
description: Use when retrieving, reading, summarizing, or adding an academic paper or algorithmic resource to the ECE 4950 research bundle.
---

# Paper Reader & Ingestion Skill

Document papers under `docs/okf/papers/` using the Open Knowledge Format (OKF). Ground technical claims in the full source to support algorithms, computer vision, motor control, and system modeling in ECE 4950.

## Workflow Overview

When the user asks to "pull", "read", "summarize", or "add" a research paper or algorithm article:

```mermaid
graph TD
    A["User Request: URL, ID, or Query"] --> B{"Source Type?"}
    B -->|arXiv URL or ID| C["Run scripts/fetch_arxiv.py"]
    B -->|Broad Search / Topic| D["Use available research tools"]
    D --> B
    C --> E["Extract Metadata & PDF Text"]
    E --> F["Generate Structured Markdown Draft"]
    F --> G["Enrich Analysis & Practical Relevance"]
    G --> H["Run scripts/okf_manager.py"]
    H --> I["Updated docs/okf/papers/index.md and docs/okf/log.md"]
```

---

## Step 1: Search and Ingestion Capabilities

### Option A: Using paper research tools (when available)
If `paper-search-mcp` is configured, it may expose tools for querying and reading academic literature across arXiv, Semantic Scholar, PubMed, bioRxiv, and CrossRef:
- **`read_arxiv_paper(paper_id)`**: Directly downloads and reads the paper text into context without writing large binary files.
- **`download_arxiv(paper_id, save_path)`**: Downloads the paper PDF to the specified local path.
- **`search_arxiv(query)`** / **`search_papers(query)`**: Searches academic repositories for literature on a topic (e.g. "washer detection computer vision", "optimal circular pick and place trajectory", "HSV color segmentation").
- **Other providers**: `read_semantic_paper`, `read_crossref_paper`, etc.

### Option B: Using `scripts/fetch_arxiv.py` (Local CLI Script)
For arXiv ingestion from the repository root:
```bash
uv run --no-project --python 3.12 scripts/fetch_arxiv.py <arxiv_id_or_url> --write
```
This utility:
1. Queries arXiv's Atom API for structured metadata (title, authors, publication date, abstract, categories).
2. Downloads the PDF into a temporary directory. Requires network access and Poppler's `pdftotext` on `PATH` or under `.tools/poppler/`.
3. Uses `pdftotext` to extract the full text for source review.
4. Generates an OKF Markdown draft under `docs/okf/papers/<slug>.md` without overwriting existing work. Without `--write`, the draft is printed to stdout.

In a restricted Windows sandbox, set `UV_CACHE_DIR` to a writable temporary directory before running `uv`.

---

## Step 2: Enrich the Paper Breakdown
Open the generated `docs/okf/papers/<slug>.md` and replace its generic analysis notes with a source-backed breakdown:

1. **Executive Summary**: Clear problem statement and overarching methodology.
2. **Key Innovations & Contributions**: Describe the paper's actual method, algorithm, or control technique.
3. **Architecture & Methodology**:
   - Algorithm formulation, detection pipeline, or mathematical model.
   - Relevant equations, coordinate transforms, filter steps, or control loops.
   - Assumptions, sensor requirements, and operational boundaries.
4. **Experimental Results & Benchmarks**:
   - Metrics reported by the paper: Accuracy, frame rate, latency, trajectory execution time, or positioning error.
   - Baseline comparisons.
   - Known limitations or failure modes (e.g., lighting sensitivity, occlusion, computational complexity).
5. **Practical Relevance to ECE 4950**: Connect to computer vision (`app.m`, `Cameratest.m`), game state representation (`GameState.m`), trajectory optimization, or Simulink motor dynamics (`SpringMotorModel_1_.slx`).
6. **BibTeX Citation**: Verify the generated citation against the source before using it elsewhere.

---

## Step 3: Index and Log
Once the paper document is written:
```bash
uv run --no-project --python 3.12 scripts/okf_manager.py --update-indices --log "Ingested paper: <Paper Title> (docs/okf/papers/<slug>.md)" --validate
```

Confirm that `docs/okf/papers/index.md` and `docs/okf/log.md` reflect the new paper.
