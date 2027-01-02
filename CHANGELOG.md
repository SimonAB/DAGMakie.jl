# Changelog

All notable changes to DAGMakie.jl will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.7] - 2027-01-02

### Added

- `@dag`, `to_julia_code(...; target=:dag)`, and `from_julia_code` now support `estimand` (`:total`, `:direct`, `:indirect`) and `intervention_preview`, keeping Graph Studio's Julia code panel in clean `@dag` syntax across all studio switches.
- Graph Studio touch and mouse ergonomics: drag an unselected node (or `Shift`-drag) to draw an edge, tap/click to select and drag to move, double-tap/click empty canvas to add a node, drag empty canvas to pan, and zoom with mouse wheel, trackpad pinch, or two-finger touch pinch.
- Graph Studio toolbar and rendering updates: compact segmented `[ − | • | + ]` zoom/fit pill, `Export ▾` dropdown (SVG, PDF, and 2× PNG with mobile share/save support), and consistent `#c04b36` crimson `×` cut marks on severed parent edges in **Preview do(·)** and the legend.

## [0.5.6] - 2027-01-01

- Trim removed and feedback edges in pixel coordinates so vertical edges stay within their endpoints. Omit arrowheads on collapsed paths (#7).
- Mark removed inputs with a cross by default. Use `show_cut_mark`, `cut_mark_color` and `cut_mark_size` to control it. Intervention figures and comparisons accept `size` as an override for `figure_size`.

## [0.5.5] - 2026-12-30

### Improved

- Accept `Symbol`, `AbstractString`, `NodeID`, or `Int` vertex references (and collections for `adjustment`) for `exposure`, `outcome`, and `adjustment` in `dagplot(::DAGState; ...)` and `dagplot!(ax, ::DAGState; ...)`.
- Widen outer-label horizontal margin estimation (`_side_label_margin_data` and `_refine_outer_label_limits!`) to account for long outer labels on both extreme and inward columns, reducing horizontal clipping without manual `limits!`.

## [0.5.4] - 2026-12-25

### Fixed

- Composite translucent node fills (`alpha < 1`, including unfilled `Latent` markers) over the axis background in `_dagplot_core!` so opaque node markers cleanly mask source/target edge tails at the node perimeter.
- Trim `MixedGraph` bidirected (`↔`) polylines against exact pixel-space marker circles (`trim_polyline_to_pixel_circles`) instead of isotropic x-axis data circles, and resolve actual `node_size` from the rendered plot so bidirected arcs stay anchored to node perimeters on anisotropic axes and custom `limits!`.

### Improved

- In `dagplot_hierarchical!`, automatically expand default `node_gap` (`1.6 -> 2.35`) and draw a two-pass white label halo (`label_halo = :auto | true | false`) on dense plates (`ne/nv > 2.5`) so interior node labels remain legible when bundled curved edges pass nearby.

## [0.5.3] - 2026-12-25

### Added

- `dagplot_reduced(g; transitive_reduction=false, warn_noncausal=true, labels=nothing, title=nothing, kwargs...)` for rendering `AbstractGraph` and `MixedGraph` diagrams with optional visual-only transitive reduction on acyclic directed edges while preserving bidirected edges and appending a non-causal warning to the title unless `warn_noncausal=false`. Documented the `CausalDynamics.jl` extension methods for `CausalGraph` and `TemporalUnrolling`.

## [0.5.2] - 2026-12-25

### Added

- `dagplot_hierarchical(::DAGState, groups; ...)` and `dagplot_hierarchical!` dispatch supporting `Latent` nodes, selection/conditioned nodes, and `MixedGraph` bidirected edges inside plates.

### Changed

- Tighter bounding-box limits, automatic curved edge routing, and gap-aware outer label alignment in `dagplot_hierarchical`.
- Raised `query_paths` defaults (`max_path_nodes = 40`, `max_path_edges = 160`) with ``O(V+E)`` skeleton pruning and directed-path prioritisation in `DAGMakieCausalInferenceExt`.

## [0.5.1] - 2026-12-16

### Added

- Hierarchical plate layout (`hierarchical_plate_layout` and `dagplot_hierarchical`) for grouped/multi-level causal graphs, with guide and API documentation.

## [0.5.0] - 2026-12-14

### Added

- Graph Studio exports trajectory graphs as readable `@dag` declarations. Explicit `graph_kind = :digraph` preserves directed graphs without positive lags. The restricted importer accepts literal node metadata and layout commands.
- Display process, interval and visit graphs with `dagplot_path_graph`. Identification remains in CausalDynamics.

## 0.4.10 - 2026-12-13

### Added

- Highlight selected subjects’ observation patterns and visit sets in Studio without changing graph semantics.
- Display observation roles and recording status with `observation_style` and local Studio overlays.

## 0.4.9 - 2026-12-12

### Added

- Guide for process, split and visit graphs in continuous-time models
  (`docs/src/guide/continuous-time-graphs.md`), with Boeken & Mooij citations
  and a hand-built DAGMakie example that matches CausalDynamics
  `diffusion_graphs` views.

## 0.4.8 - 2026-12-12

### Changed

- Require Julia 1.13+ and CausalDynamics 0.9 for the optional query extension.
- Drop the `Reexport` dependency; export selected Graphs.jl helpers directly.
- Exercise CausalDynamics certificate queries in the default test suite.

## 0.4.7 - 2026-12-06

### Changed

- Unified `@dag` block parsing into a typed internal IR (`_DagEndpoint`,
  `_DagArrow`, `_parse_dag_block`), removing `Core.eval` from `from_julia_code`,
  supporting timed string endpoints (`"H"(t)`), and replacing the manual byte
  scanner for `<->` with a literal-aware regex (handling `"""..."""`).
- Centralised `_parse_enum`, `_DAG_QUERY_ROLES`, and `_NODE_TYPE_STYLES`; switched
  `to_julia_code` and `dsep_axis_title` to `Val` dispatch; split `to_tldraw` and
  `from_tldraw` into focused helpers with `_supports_julia_literal` dispatch.
- Exposed `studio_js_assets()` from `DAGMakieBonitoExt` and removed the duplicated
  `scmNotation` fallback from `assets/studio/studio.js`.

## 0.4.6 - 2026-12-06

### Fixed

- Studio rolled-SCM MathML / LaTeX now respects each node's `temporal_support`:
  global and from-onset attributes stay unsuffixed even when the graph has
  lagged edges; pointwise parents keep edge-specific lags (#6).
- Documenter CI: include exported CausalWorkbench role colour constants
  (`COLOR_*`) in the manual.

## 0.4.5 - 2026-12-06

### Added

- `to_julia_code(...; target=:dag)` emits a readable `@dag begin … end` script
  (structure and query roles) followed by `MoveNode` lines for canvas layout.
  Graph Studio’s Julia Graph panel prefers this target and falls back to the
  command API (`:dagmakie`) when the graph needs metadata, estimands, or
  unsupported edge types. Positions stay outside `@dag`, matching lecture demos.
- `from_julia_code` accepts the `@dag` (+ optional `MoveNode`) export and the
  command script.

## 0.4.4 - 2026-12-05

### Changed

- Exposure / outcome / neutral node styling now matches CausalWorkbench muted
  fills (`COLOR_EXPOSURE_FILL` `#d9e8f3`, `COLOR_OUTCOME_FILL` `#f5dfde`,
  `COLOR_NEUTRAL_FILL` `#ffffff`) with matching strokes and dark in-node labels.
  Dagitty smart-ancestor colours (`SMART_COLOR_*`) are unchanged.

## 0.4.3 - 2026-12-05

### Added

- ASCII bidirected arrow `<-->` in `@dag begin … end` (Julia parses it; DAGitty
  `<->` does not). Prefer `begin … end` with `↔` or `<-->`.
- String-form `@dag """ … """` with the same declaration language, rewriting
  DAGitty `<->` to `↔` (quoted `"…"` literals left alone). Full `dag { … }`
  documents remain on `from_dagitty`.

## 0.4.2 - 2026-12-05

### Added

- Bidirected confounding arcs in `@dag`: Unicode `X ↔ Y`, or ASCII
  `bidirected(X, Y)` (Julia cannot parse DAGitty `<->` as an operator).
  Bidirected edges cannot carry a lag and must not be mixed into a directed
  chain. `dagplot` / `dagfigure` already lift them onto `MixedGraph`.

## 0.4.1 - 2026-12-05

### Added

- Time-indexed `@dag` endpoints in SSM form (`H(t) → S(t)`, `H(t) → H(t+1)`):
  same-step edges store `lag = 0`, positive lags upgrade `graph_kind` to
  `:digraph`. Node temporal metadata is still declared explicitly.

## 0.4.0 - 2026-12-05

### Added

- Readable `@dag` declarations with implicit node bookkeeping, and structured
  `inspect_model` output for humans and agents.
- Quarto-friendly `dagfigure`, `dagfigure_dsep`, `dagfigure_backdoor`, and
  `dagfigure_do_comparison` (return a Makie `Figure` only).
- Docs for `@dag` versus CausalDynamics `@scm`, and for plotting with the shared
  CausalDynamics `Do` token (`dagfigure_do_comparison(scm, Do(:X))` when both
  packages are loaded).
- Tagged tldraw record import/export for editable graph exchange without a
  mandatory browser or JSON dependency.
- Documentation of graph authoring, interchange guarantees and scientific
  assumptions that require explicit declarations.

### Changed

- `dagplot_dsep` / `dagfigure_dsep` use a Makie MathTeX **title**
  (`X \perp Y \mid Z`, or `\neg(X \perp Y \mid Z)` when connected) plus a plain
  **subtitle** (`d-separated` / `d-connected`) via `dsep_axis_title` /
  `dsep_axis_subtitle`. Node names come from `labels` when provided. Override
  with `title=` / `subtitle=`, or `latex_title=false`.
- `fit_node_size_to_labels` defaults to `true` (still skipped for outer labels
  or an explicit `node_size`); call sites no longer need to pass it.
- Widened `CausalDynamics` weakdep compat to include `0.7`.

### Fixed

- Keep automatic outer labels visible when plotting editable graph states;
  in-node text colours now apply only to inner labels.
- Match DAGitty's literal backslash escaping, including identifiers ending in
  a backslash, and preserve very small coordinates without exponent syntax.
- Add `to_dagitty(...; strict=true)` to reject omitted metadata, preview state
  and non-total estimands. Default export warns about these omissions.

## 0.3.0 - 2026-12-03

### Breaking

- Retired deprecated plotting keyword aliases (`auto_align_labels`,
  `auto_align_graph`, `show_original`, `relabel_nodes`); use `label_position`,
  `label_obstacle_graph`, `show_removed_edges`, and `do_node_labels`.

### Performance

- Switched outer-label auto-align to O(V+E), reused barycentric layout buffers,
  cached Graph Studio codegen, dispatched Undo/Redo cleanly, and added a
  `PrecompileTools` workload.

### Changed

- Widened `CausalDynamics` weakdep compat to include `0.6`.

## 0.2.0 - 2026-12-01

### Added

- Internal `_STUDIO_ENHANCER` hook in `dag_studio` allowing companion packages
  such as `CausalWorkbench.jl` to extend `dag_studio(...)` cleanly via multiple
  dispatch (`TemporalDAGSpec`, `(DAGState, DataFrame)`, `share = :funnel`) with
  zero type piracy or extra dependencies in `DAGMakie.jl`.
- Complete step-by-step Graph Studio, Temporal Workbench, Data/LMTP, and
  Tailscale collaborative sharing guide in `docs/src/guide/studio.md`.

## 0.1.15 - 2026-12-01

### Added

- `SetNodeMetadata` command (with undo/redo) and `panels=` side-panel plugin
  seam on `dag_studio` / `DAGMakieBonitoExt`, enabling companion workbenches
  such as `CausalWorkbench.jl` to mount alongside the SVG studio canvas.
- `Directed (lag 1)` and `Directed (lag 2)` edge options in the studio toolbar
  for constructing lagged feedback edges in `:digraph` mode.
- Studio roadmap documentation in `docs/src/guide/studio.md` and
  `docs/src/roadmap.md`.

### Changed

- Reciprocal directed edges (`A → B` and `B → A`) in the browser studio curve
  apart on opposite sides with tangent-aligned arrowheads instead of
  overlapping.
- Newly added studio nodes receive short sequential IDs (`n1`, `n2`, …) instead
  of raw UUIDs.

## 0.1.14 - 2026-11-29

### Added

- Editable graph state with stable node IDs, validated commands, undo and redo,
  and static plotting at the stored positions.
- DAGitty import and export, generated Julia for DAGMakie and CausalDynamics,
  and a restricted reader for editable DAGMakie Julia.
- An optional Bonito browser studio with per-tab state, live path highlighting,
  ghost-edge previews, MathML formulas, LaTeX copying, and CairoMakie SVG and
  PDF downloads.
- Optional graphical identification for total, controlled direct, and natural
  indirect effects. Total-effect queries can include a CausalDynamics
  certificate.

### Fixed

- Generated Julia preserves the selected estimand when reapplied.
- MathML retains repeated reference-exposure terms in natural indirect and
  front-door formulas.

## [0.1.13] - 2026-11-28

### Fixed

- `resolve_outer_labels` and its callers (`dagplot!`, `dagplot_intervention!`,
  `dagplot_comparison`, `dagplot_highlighted!`, `dagplot!(::MixedGraph)`,
  `apply_smart_kwargs`, `apply_temporal_smart_kwargs`) now honour
  `auto_align_labels::Bool` consistently across node spacing and label placement
  when `label_position` is omitted, and throw an `ArgumentError` on conflicting
  explicit `label_position` + `auto_align_labels`.
- Removed duplicate `DEFAULT_NODE_COLOR` export in `src/DAGMakie.jl`.
- Fixed `ext/DAGMakieCausalDynamicsExt.jl` docstring default (`show_exogenous=true`),
  broken `CHANGELOG.md` guide link, stale `smart=` / `treatment=` alias claims,
  and `README.md` CI / Aqua QA descriptions.

### Added

- Added `CausalInference` to `[targets] test` and `test/test_causalinference_ext.jl`
  covering `DAGMakieCausalInferenceExt` (`dsep_status`, `min_backdoor_adjustment`,
  `ancestor_sets`, `dagplot_dsep`, `dagplot_adjustment`, and `color_by=:adjustment`).

### Changed

- Updated `CITATION.cff`, `codemeta.json` (including author metadata), and
  `.github/workflows/CompatHelper.yml` (`setup-julia@v3`).

## [0.1.12] - 2026-11-09

### Fixed

- `dagplot!` and `dagplot_intervention!` now preserve an explicit
  `auto_align_labels` choice through to the renderer.
- `dagplot_comparison` links the two panel axes so zooming and panning retain a
  shared scale.

## [0.1.11] - 2026-08-29

### Added

- Optional `edge_weights` for `dagplot` / `dagplot!`: negative declared weights
  render as inhibitory `-|` terminals via [`edge_terminal_markers`](@ref) and
  [`INHIBITORY_EDGE_MARKER`](@ref). Accepts a per-edge vector or structural
  matrix `B` with `B[i, j]` on `j → i`. Feedback overlays honour the same
  terminals when trimming curved edges.
- Clarity unit tests: export diet for glyph / `resolve_*` helpers, preferred
  `color_by`/`exposure` colouring, and confirmation that legacy `smart=` /
  `treatment=` no longer drive role fills.
- [BOUNDARIES.md](BOUNDARIES.md); getting-started temporal glyph example
  (circle vs `:interval_summary`).
- Key-aware temporal plotting: [`temporal_layout`](@ref) and
  [`dagplot_temporal`](@ref) place pointwise keys `(v, t)` at column `t` and
  single-node keys `(v, nothing)` at `onset_times`. No rectangular time grid
  is required. CausalDynamics extends `dagplot_temporal` for
  `TemporalUnrolling`.
- [`interval_summary_node_marker`](@ref) and
  [`marker_for_value_representation`](@ref): the rounded rectangle is drawn
  **only** for `value_representation = :interval_summary`; states, events,
  attributes, trajectories, and every temporal support use a circle. Shape
  never encodes endurance, support, or node count.
- `dagplot_temporal` accepts `value_representations`, `temporal_supports`
  (carried, not drawn), and an optional `graph_kind` title annotation.
- `do_surgery` may refuse process/semantic `graph_kind` unless
  `allow_non_causal=true` (callers should pass a causal projection).
- [Terminology](docs/src/terminology.md) page for the temporal plotting
  lexicon; Whitehead glossary terms stay in the CDCS book.
- Temporal smart-role propagation for time-unrolled DAGs ([#5](https://github.com/SimonAB/DAGMakie.jl/issues/5)):
  [`propagate_temporal_smart_roles`](@ref), [`smart_style_for_temporal_graph`](@ref),
  [`temporal_role_styling`](@ref), [`apply_temporal_smart_kwargs`](@ref), and
  indexing helpers [`temporal_node_index`](@ref) / [`temporal_variable_time`](@ref).
- [`dagplot_time_indexed`](@ref) applies propagated `color_by` styling when
  `exposure` / `outcome` are set (scalar indices or `(variable, time)` tuples).
- `color_by = :ancestors_temporal` as an explicit alias for temporal plots.

### Fixed

- `dagplot!` now routes `labels=` / `nlabels=` through `resolve_nlabels`, so
  conflicting pairs throw instead of silently preferring `labels=`.

### Changed

- Unit tests: trim empty/duplicate outer-label checks; add `resolve_nlabels`
  conflict and `color_by` contract error coverage.
- **Breaking:** default `label_position` is `:outer` (compact [`OUTER_LABEL_NODE_SIZE`](@ref)
  markers, dark external labels, auto-aligned gaps). Use `label_position=:inner` with
  `fit_node_size_to_labels=true` for the previous in-node white-label style.
- [`default_style`](@ref) targets outer labels; [`DEFAULT_LABEL_FONTSIZE`](@ref) is `13`;
  [`DEFAULT_PADDING`](@ref) is `0.38`.
- `fit_node_size_to_labels` defaults to `false` (opt in for in-node oval markers).
- `dagplot!` applies label-aware axis limits when outer labels are active (pre- and
  post-`graphplot!` refinement under `DataAspect`).

### Breaking

- Removed `enduring_node_marker` / `ENDURING_NODE_MARKER` / `AUTO_ALIGN_*`
  public aliases. Use `interval_summary_node_marker` and `OUTER_LABEL_*`.
- Removed dagplot synonyms `smart=`, `treatment=`, `auto_align_labels=`,
  `auto_align_graph=`. Prefer `color_by=`, `exposure=`, `label_position=`,
  `label_obstacle_graph=`.
- Unexported `resolve_*` helpers and vaccine-nutrition demo constructors;
  qualify as `DAGMakie.…` when needed (visual-grammar guide still documents
  demos).

## [0.1.10] - 2026-08-22

### Changed

- **`edge_routing`** and **`CurvedEdge`**: edges straight by default; curve per edge
  with `:curved`, [`CurvedEdge`](@ref) (default bow [`DEFAULT_EDGE_BOW`](@ref)),
  a bow fraction (`Real`), or `CurvedEdge(distance=…)` for GraphMakie bend angle
  (``γ = 2\\operatorname{atan}(2d/L)``). Legacy **`straight_edges`** remains
  shorthand for `:straight`.
- Default `long_edge_routing` is `:quadratic` (Bézier samples when an edge is
  curved); `:natural_cubic` remains available. Other styles: `:none`, `:rounded`,
  `:tangents`, `:curve_distance`.
- Removed automatic skip-chord obstacle routing (`:auto`); curvature is explicit
  via `edge_routing` only.

## [0.1.9] - 2026-08-21

### Fixed

- Feedback and bidirected overlays normalise `(width, height)` node sizes to a
  scalar extent before calling GraphMakie `distance_between_markers`, so fitted
  ovals work with **General** GraphMakie 0.6.6 (which multiplies sizes directly;
  the SimonAB fork already used `maximum` internally).

## [0.1.8] - 2026-08-21

### Changed

- Documentation and examples prefer the discoverable names below.
- Discoverable keyword aliases (legacy names kept):
  - `color_by` (was `smart`); `exposure` (alias of `treatment`)
  - `labels` (alias of `nlabels`); `label_obstacle_graph` (was `auto_align_graph`)
  - `show_removed_edges` (was `show_original`); `do_node_labels` (was `relabel_nodes`)
  - `OUTER_LABEL_*` constants (aliases of `AUTO_ALIGN_*`)
- Default within-layer `node_gap` is [`DEFAULT_NODE_GAP_INNER`](@ref) (`2.6`) when
  `label_position=:inner`, and [`DEFAULT_NODE_GAP_OUTER`](@ref) (`1.8`) when
  `label_position=:outer` (was a flat `1.8` for both).
- Document `layout_mode = :auto` as the default (docs no longer imply `Spring()`)
- Barycentric layer sweeps: 6 passes (was 4)
- Highlight node/edge colours: **first listing wins** when duplicates appear
- `label_position=:outer` (and legacy `auto_align_labels=true`) defaults to
  [`OUTER_LABEL_NODE_SIZE`](@ref) (19) unless `node_size` is set explicitly
  (in-node themes stay larger).
- Resolve docs: CausalInference ≥0.19.4 allows GraphMakie 0.6 in one environment
  with CausalDynamics; dual-env guidance retired.

### Added

- `label_position = :inner | :outer`: discoverable placement for node labels
  (`:outer` = outside in the largest angular gap). Legacy `auto_align_labels=true`
  remains a synonym for `:outer`.
- `fit_node_size_to_labels=true` **by default** for in-node labels: size markers
  from each label (short → round circle; wide → oval via [`FIT_NODE_MARKER`](@ref)
  + `(width, height)`), via [`estimate_label_pixel_size`](@ref) /
  [`node_size_for_inner_label`](@ref) / [`fit_node_sizes_to_labels`](@ref). Pass
  `false` (or set `node_size`) to keep a uniform size. Skipped for
  `label_position=:outer`.
- Long-range forward edges that skim intermediate nodes receive GraphMakie
  waypoints (cubic spline) so skip chords do not draw through nodes
- `count_layered_crossings` for layered quality checks
- Guide page Output Quality (later folded into the main guides)
- Optional `DAGMAKIE_PERF=1` layout/render budgets in `test/test_perf.jl`
- Geometry regressions for skip chords, Unicode single-node limits, shared
  comparison layouts, and `show_backdoor=false`

### Fixed

- Documenter build: docstring aliases for `AUTO_ALIGN_*`, export/document
  `apply_smart_kwargs`, and import packages in the `basic-fit` `@example`.
- `fit_node_size_to_labels` now uses `Makie.Circle` ([`FIT_NODE_MARKER`](@ref))
  instead of `:circle`, whose BezierPath draws at ~70% of `markersize` and made
  fitted ovals too small for the labels (e.g. intro `fig-cdm-diagram`).
- Removed-edge overlays in `dagplot_intervention!` (`show_removed_edges=true`) now
  trim against the plot’s actual `node_size` / `node_marker` (including fitted
  ovals), so grey dashed arrows meet the node boundary instead of the in-node
  label.
- `color_by` + `label_position=:outer` now uses [`OUTER_LABEL_COLOR`](@ref)
  for outer labels (smart’s white in-node colours were kept before and were
  unreadable on the figure background).
- Intervention plots with `label_position=:outer` and `show_removed_edges=true` now
  align labels against the factual DAG, so grey removed parent edges count as
  obstacles (same placement as the left panel of `dagplot_do_comparison`).

## [0.1.7] - 2026-08-09

### Changed

- DiD SWIG defaults restore non-scalar `node_size` tuples (`Y₁(0)` `(132, 84)`,
  `a=0` `(105, 80)`) now that GraphMakie **0.6.6** includes
  [MakieOrg/GraphMakie#259](https://github.com/MakieOrg/GraphMakie.jl/pull/259).
- `[compat] GraphMakie` is `"0.6.6"` (registry 0.6.5 still errors on tuple sizes).

## [0.1.6] - 2026-08-04

### Changed

- DiD SWIG default node sizes are scalars (not width/height tuples) so package
  tests pass against registry GraphMakie before the non-scalar `node_size` fix
  ([MakieOrg/GraphMakie#259](https://github.com/MakieOrg/GraphMakie.jl/pull/259))
  is released. CI/docs no longer pin a GraphMakie fork for AutoMerge.

### Fixed

- `graph_from_structural_matrix` atol test asserted the wrong edge count
  (atol drops *small* entries, not the large diagonal).

### Added

- [`graph_from_structural_matrix`](@ref): build a `SimpleDiGraph` from a structural
  weight matrix $B$ (same `B[i,j]` on $j\to i$ convention as
  [`structural_edge_labels`](@ref)), including self-loops for non-zero diagonal
  entries so GraphMakie can draw self-pointing arcs.
- Compact default `selfedge_size` ([`DEFAULT_SELFEDGE_SIZE`](@ref) = 0.25) when
  the graph has self-loops and the caller does not set `selfedge_size`.
- [`ensure_structural_self_loops!`](@ref) and default
  `structural_edge_labels(...; ensure_self_loops=true)`: a non-zero diagonal on
  $B$ adds missing self-loops on `g` before labels are built.

### Fixed

- Layout classification ignores self-loops, so a diagonal structural weight no
  longer forces cyclic / flat layout on an otherwise acyclic DAG.
- Basic guide “Outside the node” example: GraphMakie only offsets labels along
  `nlabels_align`, so a positive `nlabels_distance` with the default
  `(:center, :center)` left black text inside the markers. The example now sets
  `nlabels_align = (:center, :bottom)` and documents the requirement.
- `dagplot` warns when `nlabels_distance > 0` but align remains centred.
- `structural_edge_labels` warns when off-diagonal non-zero `B` entries have no
  matching edge in `g` (diagonal self-loops are ensured automatically by default).

## [0.1.5] - 2026-07-31

### Added

- Dagitty-style `smart=true` / `:ancestors` / `:adjustment` node colouring on
  `dagplot` (exposure, outcome, ancestral roles; optional adjustment emphasis).
  Uses CausalInference.jl ancestors when loaded; Graphs fallback otherwise.
  See `dagplot_smart` and `guide/causal.md`.
- Guide examples for smart colouring (default vs smart, full role palette,
  adjustment emphasis, fork + smart).
- Guide page `guide/skeletons_and_time.md` for CPDAG skeletons and time-indexed
  grids.
- [`structural_edge_labels`](@ref): build GraphMakie `elabels` from a structural
  parameter matrix `B` (or a custom vector), with optional Makie `LaTeXString`
  maths on edges. (`edge_coefficient_labels` remains as a deprecated alias.)
  Documented with rendered examples in Getting started and Basic plotting;
  `dagplot` documents `elabels` / `elabels_*` passthrough.

## [0.1.4] - 2026-07-31

### Added

- Visual grammar for interactions and DiD SWIGs: `EffectMeasure` / `SwigFixed`
  node types, `Modifier` edge type, `modifier_edge`, and companion plot helpers
  `dagplot_vaccine_nutrition_interaction` / `dagplot_did_swig`.
- Guide page `guide/visual_grammar.md` documenting node/edge conventions and
  the two worked examples.
- Undirected CPDAG stroke defaults: undirected `SimpleGraph` plots suppress
  arrowheads (`arrow_show=false`) and use `UNDIRECTED_EDGE_COLOR`; convenience
  `dagplot_skeleton` wraps [`digraph_skeleton`](@ref).

## [0.1.3] - 2026-07-31

### Added

- `time_indexed_layout` / `dagplot_time_indexed` for graphs unrolled over occasions
  (column = time, row = variable; matches CausalDynamics `unroll_temporal_dag` order).
- `digraph_skeleton` to collapse opposing digraph edges into an undirected
  SimpleGraph (CPDAG-style PC displays).
- Undirected `SimpleGraph` inputs are treated as acyclic for layout metadata
  (avoids SCC on undirected graphs when plotting skeletons).

## [0.1.2] - 2026-07-29

### Changed

- Clarified that `do_surgery` / `do_surgery!` are **display-only** (plot
  mutilation), not CausalDynamics identification APIs.
- Documented that `ext/DAGMakieCausalDynamicsExt.jl` remains intentionally
  unregistered until CausalDynamics is on General.

## [0.1.1] - 2026-07-23

### Changed

- **Breaking:** Identification APIs removed from DAGMakie. Use CausalInference.jl
  (optional extension) or CausalDynamics.jl for d-separation and adjustment sets.
  `dagplot_*` helpers take precomputed `adjustment` / `paths`, or auto-compute when
  `using CausalInference`.
- Optional `CausalInference` weakdep / `DAGMakieCausalInferenceExt`.
- Dropped local monorepo `[sources]` so the release resolves GraphMakie and
  CausalInference from General.
- Compat tightened to `GraphMakie = "0.6"` and `Makie = "0.24"` (registry
  CausalInference still caps GraphMakie at 0.5, so it is not in the default
  test target).
- Defensive GraphMakie attribute access (`:to_px`, `:nlabels_align_processed`)
  with headless fallbacks.

## [0.1.0] - 2026-07-20

### Added

- Initial release of DAGMakie.jl
- Note: the CausalDynamics.jl package extension is deferred until CausalDynamics is registered in General; `ext/DAGMakieCausalDynamicsExt.jl` remains in-tree for a follow-up release
- Core `dagplot` and `dagplot!` functions for DAG visualisation
- Automatic label alignment to avoid edge overlaps
- Publication-ready theme with clean styling
- `DAGSpec` type for declarative DAG specification
- Node type system (`Observed`, `Latent`, `Treatment`, `Outcome`, etc.)
- Convenience functions for common patterns:
  - `dagplot_chain`, `dagplot_fork`, `dagplot_collider`
  - `dagplot_confounding`, `dagplot_mediation`
- `MixedGraph` type for bidirected edges (unmeasured confounding)
- Bidirected edge visualisation as curved arcs
- Convenience functions for confounded graphs:
  - `dagplot_confounded`, `dagplot_frontdoor`
  - `dagplot_iv_confounded`, `dagplot_m_bias`
- Path finding algorithms:
  - `find_all_paths`, `find_directed_paths`, `find_backdoor_paths`
- d-separation testing with `is_d_separated`
- Adjustment set computation:
  - `is_valid_adjustment_set`, `find_minimal_adjustment_set`
  - `list_all_adjustment_sets`
- Path highlighting visualisation:
  - `dagplot_backdoor`, `dagplot_dsep`
  - `dagplot_causal_paths`, `dagplot_adjustment`
- Intervention (do-operator) support:
  - `do_surgery` for graph modification
  - `dagplot_intervention`, `dagplot_do`
  - `dagplot_comparison`, `dagplot_do_comparison`
- CausalDynamics.jl integration via package extension:
  - Direct plotting of SCM types
  - Integration with CausalDynamics analysis functions
  - `causal_analysis` and `print_causal_analysis` helpers

[0.1.13]: https://github.com/SimonAB/DAGMakie.jl/releases/tag/v0.1.13
[0.1.12]: https://github.com/SimonAB/DAGMakie.jl/releases/tag/v0.1.12
[0.1.11]: https://github.com/SimonAB/DAGMakie.jl/releases/tag/v0.1.11
[0.1.10]: https://github.com/SimonAB/DAGMakie.jl/releases/tag/v0.1.10
[0.1.1]: https://github.com/SimonAB/DAGMakie.jl/releases/tag/v0.1.1
[0.1.0]: https://github.com/SimonAB/DAGMakie.jl/releases/tag/v0.1.0
