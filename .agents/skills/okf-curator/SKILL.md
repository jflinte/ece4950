---
name: okf-curator
description: Use when adding or maintaining research concepts, indexes, links, or metadata in the ECE 4950 OKF bundle.
---

# OKF Curator Skill

Maintain the ECE 4950 research bundle under `docs/okf/`.

## Responsibilities of the Curator
1. **Catalog Maintenance**: Ensure all conceptual files in `docs/okf/papers/`, `docs/okf/methods/`, `docs/okf/hardware/`, `docs/okf/projects/`, and `docs/okf/notes/` have valid YAML frontmatter.
2. **Graph Connectivity**: Weave semantic cross-links between concepts (e.g. methods link to papers; hardware links to projects; papers link to experiments).
3. **Index Refreshing**: Ensure category `index.md` files and `docs/okf/index.md` accurately summarize the bundle.
4. **Audit Trail**: Ensure changes are recorded in `docs/okf/log.md`.

## ECE 4950 Content Guide

Use OKF to preserve the research, algorithmic design, and engineering reasoning behind the ECE 4950 automated gameboard washer-sorting system. Keep detailed findings in concept pages; this skill is the checklist.

| Category | Capture |
| --- | --- |
| `projects/` | System architecture, UI design (`app.m`, debugging views), game state management (`GameState.m`), washer sorting workflow, design decisions, and open questions. |
| `methods/` | Algorithmic techniques: Computer vision (color segmentation, centroid detection, angle calculation, camera alignment), motion planning, trajectory optimization, motor control, and state machine transitions. |
| `papers/` | Academic literature and technical papers on computer vision, sorting algorithms, robotics, and motor dynamics. |
| `notes/` | Experimental results and calibration tests: Camera calibration, lighting thresholds, motor degree accuracy (`DegreeTest.m`, `Cameratest.m`), and timing benchmarks. |
| `hardware/` | Specifications and interfacing for cameras, stepper/servo motors, electromagnets, sensors, and the mechanical spring-motor rig (`SpringMotorModel_1_.slx`). |

For algorithmic claims, distinguish **theoretical formulation** from **experimental/measured behavior**. Cross-link project, method, paper, hardware, and experiment pages where they inform one another.

---

## Standard Procedures

### Adding a New Concept
1. Determine the category folder (`methods/`, `hardware/`, `projects/`, or `notes/`).
2. Create `docs/okf/<category>/<snake_case_slug>.md`.
3. Add required frontmatter:
   ```yaml
   ---
   type: Method # or Paper, Hardware, Project, Note
   title: "Concept Title"
   description: "One or two sentences explaining what this concept is and why it matters."
   timestamp: 2026-10-29T13:00:00Z
   tags: ["relevant", "keywords"]
   resource: "https://source.example.org"
   ---
   ```
4. Write structured markdown body with headers, tables, code blocks, or diagrams.
5. Add links to related concepts:
   - Sibling folder: `[Related Paper](../papers/example.md)`
   - Same folder: `[Related Method](./other_method.md)`
6. Run maintenance:
   ```bash
   uv run --no-project --python 3.12 scripts/okf_manager.py --update-indices --log "Created concept: <Category>/<Slug>" --validate
   ```

### Health Check & Validation
Run validation anytime files are renamed, moved, or deleted:
```bash
uv run --no-project --python 3.12 scripts/okf_manager.py --validate
```
The script will report:
- Missing required OKF fields (`type`).
- Missing recommended fields (`title`, `description`).
- Broken internal links (links pointing to nonexistent files).

In a restricted Windows sandbox, set `UV_CACHE_DIR` to a writable temporary directory before running `uv`.
