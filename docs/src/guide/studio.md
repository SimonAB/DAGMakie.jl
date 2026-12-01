## Causal graph studio

```@meta
CurrentModule = DAGMakie
```

`dag_studio` serves a reactive, browser-based causal DAG editor backed by a
pure-Julia [`DAGState`](@ref) and validated command bus. Import a graph from
DAGitty or Julia, or construct one interactively. The example below compares
leaving an M-bias collider unconditioned against opening the backdoor path:

```julia
using DAGMakie, Bonito, CausalInference, CairoMakie

state = from_dagitty("""
    dag {
        X [exposure, pos="0,0"]
        Y [outcome, pos="4,0"]
        A [pos="0,2"]
        C [pos="2,2"]
        B [pos="4,2"]
        A -> X
        A -> C <- B
        B -> Y
        X -> Y
    }
    """)
server = dag_studio(state; port=8090)
```

Open `http://127.0.0.1:8090`. Each browser tab receives its own isolated copy
of `state`. Run `close(server)` when finished.

### Interactive editing

- **Nodes:** click **Add node** then click the canvas; drag any node to move it
  without re-running identification. Select a node to rename it or toggle
  **Exposure**, **Outcome**, **Condition**, **Latent**, or **Preview do(·)**.
- **Edges:** choose **Directed edge**, **Directed (lag 1)**, **Directed (lag 2)**,
  or **Bidirected edge** in the toolbar, hold `Shift`, and drag between nodes.
  Hovering over a destination previews the identification impact before
  committing. Reciprocal directed edges curve cleanly apart, and clicking an
  edge (using its wide invisible hitbox) selects it.
- **Deletion and history:** press `Delete` or `Backspace` (outside text inputs)
  or click **Remove** to delete the selected node or edge. **Undo** and
  **Redo** step through all semantic, query, and layout commands.

### Identification, direct effects, and graphical surgery

Loading `CausalInference` enables live graphical identification and path
diagnostics; loading `CausalDynamics` also attaches an `IdentificationResult`
certificate for total-effect queries.

- **Target estimand:** switch between **Total effect** (backdoor, covariate
  adjustment, and frontdoor criteria), **Direct effect** (controlled direct
  effect via minimal d-separation on ``G \setminus \{X \to Y\}``, reporting
  zero when no direct edge ``X \to Y`` exists), and **Indirect effect**
  (natural indirect effect via Pearl's mediation formula under sequential
  ignorability).
- **Inclusion-minimal adjustment sets and diagnostics:** reported adjustment
  sets are pruned to be inclusion-minimal. Conditioning diagnostics distinguish
  M-bias, overcontrol (conditioning on a mediator or its descendant),
  post-treatment collider / selection bias, and case-control bias, matching the
  18 models of Cinelli, Forney & Pearl (2024).
- **Typeset formulas:** identified effects display a Pearlian summary alongside
  offline MathML notation (e.g.
  ``P(Y \mid \operatorname{do}(X)) = \sum_{Z} P(Y \mid X, Z)\, P(Z)``) and a
  **Copy LaTeX** button.
- **Preview do(·):** toggling **Preview do(·)** on one or more nodes severs
  their incoming edges non-destructively (graph surgery ``G_{\overline{W}}``)
  and updates both path highlighting and adjustment sets live.

### Visual legend

An inline legend below the canvas summarises node and path conventions:

- **Causal path** (green): open directed causal pathways from exposure to
  outcome (in direct-effect mode, only the direct edge ``X \to Y``).
- **Biasing path** (crimson): open non-causal or unblocked indirect paths.
- **Blocked path** (dashed brown): paths blocked by conditioning or an
  unconditioned collider.
- **Latent** (dashed node and incident edges): unmeasured variables excluded
  from adjustment sets.
- **do(·) severed** (faded dashed edges): incoming edges removed under
  **Preview do(·)**.

### Code round-trip and figure export

Open **Graph code** to inspect or edit the graph as **Julia** (default) or
**DAGitty** syntax and apply changes back to the canvas. Julia retains the
selected target estimand. DAGitty import starts with the total effect.
Loading `CairoMakie`
enables one-click **SVG** and **PDF** downloads preserving the exact canvas
layout.

### Studio roadmap

`dag_studio` implements Phases 0 and 1 of the CDCS
[Causal Workbench RFC](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/CAUSAL_WORKBENCH_RFC.md)
(see also [Roadmap](@ref)). Planned extensions build on the same
[`DAGState`](@ref) and validated command bus in a companion
`CausalWorkbench.jl` package so `DAGMakie.jl` stays lean:

- **Time-scrubber & temporal unrolling (Phase 2, available in `CausalWorkbench.jl`):**
  exposes `CausalDynamics.jl` orthogonal temporal fields (`temporal_support`,
  `value_representation`, `ReferentSpec`, edge lags) with a horizon slider
  animating rolled feedback graphs into time-indexed slices and flagging
  treatment–confounder feedback:

  ```julia
  using DAGMakie, CausalDynamics, CausalWorkbench, Bonito

  state = DAGState(; graph_kind = :digraph)
  apply_command!(state, AddNode(NodeID("G"), "Genotype"; position = (0.0, 3.0),
      metadata = Dict(:temporal_support => :global, :value_representation => :attribute, :referent_id => :host)))
  apply_command!(state, AddNode(NodeID("A"), "Treatment"; position = (0.0, 1.5),
      metadata = Dict(:temporal_support => :pointwise, :value_representation => :event)))
  apply_command!(state, AddNode(NodeID("L"), "ImmuneState"; position = (2.0, 2.5),
      metadata = Dict(:temporal_support => :pointwise, :value_representation => :state)))
  apply_command!(state, AddNode(NodeID("Y"), "Burden"; position = (4.0, 1.5),
      metadata = Dict(:temporal_support => :pointwise, :value_representation => :interval_summary)))
  apply_command!(state, AddEdge(NodeID("G"), NodeID("L"); lag = 0))
  apply_command!(state, AddEdge(NodeID("A"), NodeID("L"); lag = 0))
  apply_command!(state, AddEdge(NodeID("A"), NodeID("Y"); lag = 0))
  apply_command!(state, AddEdge(NodeID("L"), NodeID("Y"); lag = 0))
  apply_command!(state, AddEdge(NodeID("Y"), NodeID("L"); lag = 1))
  apply_command!(state, SetQuery(DAGQuery(exposure = [NodeID("A")], outcome = [NodeID("Y")])))

  server = causal_workbench(state; port = 8091, horizon = 3)
  ```
- **Executable mechanisms & on-node sparklines (Phase 2):** attach
  `CausalDynamics` SCM/CDM and SciML ODE/SDE mechanisms to nodes, showing
  inline marginal/trajectory sparklines (observational, interventional,
  counterfactual) and unit-level abduction–action–prediction trajectories.
- **Data falsification & certified estimation (Phase 3):** drop in a
  CSV/DataFrame to test implied d-separations directly on the canvas, and
  launch `CausalTargeted.jl` / `CausalMediation.jl` estimation plans gated by
  `IdentificationResult` certificates with positivity diagnostics.
- **Offline Quarto widgets & agent command bus (Phase 4):** export
  zero-server interactive HTML/SVG widgets for online book chapters and expose
  the validated command bus over local JSON-RPC / MCP.

```@docs
dag_studio
evaluate_query
preview_command
```
