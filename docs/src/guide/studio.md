## Causal graph studio

```@meta
CurrentModule = DAGMakie
```

`dag_studio` is the single interactive entry point across the CDCS stack. With
`DAGMakie` + `Bonito`, it serves a lightweight browser DAG editor backed by a
pure-Julia [`DAGState`](@ref) and validated command bus. When
`CausalWorkbench` is also loaded, multiple dispatch on `dag_studio(...)`
automatically adds temporal unrolling, executable shared-`U` counterfactual
sparklines, data falsification, certified LMTP estimation, and live
multi-editor sharing over Tailscale HTTPS.

### Step 1 — Launch the DAG Studio locally

Declare a graph with [`@dag`](@ref), import from DAGitty (`from_dagitty`), or
start from an empty `DAGState()`. The example below opens an M-bias DAG so you
can compare leaving the collider unconditioned against conditioning on it:

```julia
using DAGMakie, Bonito, CausalInference, CairoMakie

state = @dag begin
    A → X
    A → C
    B → C
    B → Y
    X → Y
    exposure = X
    outcome = Y
end
server = dag_studio(state; port = 8090)
```

Open `http://127.0.0.1:8090`. Each browser tab receives its own isolated copy
of `state`. Run `close(server)` when finished.

#### Interactive editing

- **Nodes:** double-tap or double-click empty canvas (or click **Add node** then
  click/tap the canvas) to add a node (new nodes receive short sequential IDs
  `n1`, `n2`, …). Tap or click a node to select it, then drag to move it
  without re-running identification; use the controls below to rename it or
  toggle **Exposure**, **Outcome**, **Condition**, **Latent**, or
  **Preview do(·)**.
- **Edges:** choose **Directed edge**, **Directed (lag 1)**,
  **Directed (lag 2)**, or **Bidirected edge** in the toolbar, then drag from
  an unselected node (or hold `Shift` and drag from any node) to another node.
  Hovering over a destination previews the identification impact before
  committing. Reciprocal directed edges curve cleanly apart, and clicking or
  tapping an edge (using its wide invisible hitbox) selects it.
- **Pan and zoom:** drag empty canvas to pan; zoom with the mouse wheel,
  trackpad pinch, or two-finger touch pinch; or use the compact
  `[ − | • | + ]` segmented pill in the toolbar to zoom out, fit the graph, or
  zoom in.
- **Deletion and history:** press `Delete` or `Backspace` (outside text inputs)
  or click **Remove** to delete the selected node or edge. **Undo** and
  **Redo** step through all semantic, query, and layout commands.

#### Identification, direct/indirect effects, and graphical surgery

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
- **Typeset formulas (SCM, Expectation, Distribution):** below the diagram,
  offline MathML discloses all three mathematical representations side-by-side,
  each with its own **LaTeX** copy button:
  1. **SCM** — structural equations ``Y := f_Y(\operatorname{Pa}(Y), U_Y)``
     (updating to ``X := x`` under **Preview do(·)**, showing shared ``U_{A,B}``
     for bidirected edges and lag subscripts when lagged edges are present, and
     focusing on the selected node or outcome).
  2. **Expectation** — measure-agnostic identification estimand (e.g.
     ``\mathbb{E}[Y^{\operatorname{do}(x)}] = \mathbb{E}_Z[\mathbb{E}[Y \mid x, Z]]``).
  3. **Distribution** — Pearl's distributional formula (e.g.
     ``P(Y \mid \operatorname{do}(X)) = \sum_{Z} P(Y \mid X, Z)\, P(Z)`` and
     ``P(Y \mid \operatorname{do}(X, M)) = \sum_{W} P(Y \mid X, M, W)\, P(W)``).
- **Preview do(·):** toggling **Preview do(·)** on one or more nodes severs
  their incoming edges non-destructively (graph surgery ``G_{\overline{W}}``),
  marking severed parent edges with `#c04b36` crimson `×` cut marks and updating
  both path highlighting and adjustment sets live.

#### Visual legend

An inline legend below the canvas summarises node and path conventions:

- **Causal path** (green): open directed causal pathways from exposure to
  outcome (in direct-effect mode, only the direct edge ``X \to Y``; in
  indirect-effect mode, only directed paths of length ``\ge 2``).
- **Biasing path** (crimson): open non-causal or unblocked indirect paths.
- **Blocked path** (dashed brown): paths blocked by conditioning or an
  unconditioned collider.
- **Latent** (dashed node and incident edges): unmeasured variables excluded
  from adjustment sets.
- **do(·) severed** (faded dashed edges with `#c04b36` crimson `×` cut marks):
  incoming edges removed under **Preview do(·)**.

#### Code round-trip and figure export

Open **Graph code** to inspect or edit the graph as **Julia** (default) or
**DAGitty** syntax and apply changes back to the canvas. The Julia panel prefers
a readable `@dag begin … end` script (including `estimand` and
`intervention_preview`) followed by `SetNodeMetadata` and `MoveNode` commands,
staying in clean `@dag` syntax across all studio switches. An explicit
`graph_kind = :digraph` preserves a directed graph without positive lags. The
panel uses the validated command form only for features outside `@dag`, such as
edge metadata, distinct identifiers and labels, or specialised node types. Julia
retains the selected target estimand and `do(·)` preview; DAGitty import starts
with the total effect. Use the **Export ▾** dropdown to download **2× PNG**
(with mobile share/save support) or, with `CairoMakie` loaded, **SVG** and
**PDF** preserving the exact canvas layout.

---

### Step 2 — Temporal unrolling & executable dynamics (`CausalWorkbench`)

Loading `CausalWorkbench` alongside `DAGMakie` extends `dag_studio(...)` via
multiple dispatch. Passing a `:digraph` state (or a
`CausalDynamics.TemporalDAGSpec`) automatically mounts the **Time-Scrubber**
(``t = 0 \dots T``), obstacle-avoiding unrolled layout, longitudinal feedback
diagnostics, and **Executable dynamics & shared-`U` counterfactuals** sparklines:

```julia
using DAGMakie, CausalDynamics, CausalWorkbench, Bonito

state = @dag begin
    G(t) → L(t) → Y(t)
    A(t) → L(t)
    A(t) → Y(t)
    Y(t) → L(t+1)
    exposure = A
    outcome = Y
end
apply_command!(state, SetNodeMetadata(NodeID("G"), Dict(
    :temporal_support => :global, :value_representation => :attribute, :referent_id => :host)))
apply_command!(state, SetNodeMetadata(NodeID("A"), Dict(
    :temporal_support => :pointwise, :value_representation => :event)))
apply_command!(state, SetNodeMetadata(NodeID("L"), Dict(
    :temporal_support => :pointwise,
    :value_representation => :state,
    :mechanism => NodeMechanism(
        intercept = 0.2,
        weights = Dict(:G => 0.4, :A => 0.5, :Y => 0.6),
        noise_sd = 0.3,
        link = :linear,
    ),
)))
apply_command!(state, SetNodeMetadata(NodeID("Y"), Dict(
    :temporal_support => :pointwise,
    :value_representation => :interval_summary,
    :mechanism => NodeMechanism(
        intercept = 1.5,
        weights = Dict(:A => -0.8, :L => -0.7),
        noise_sd = 0.3,
        link = :softplus,
    ),
)))
apply_command!(state, MoveNode(NodeID("G"), (0.0, 3.0)))
apply_command!(state, MoveNode(NodeID("A"), (0.0, 1.5)))
apply_command!(state, MoveNode(NodeID("L"), (2.0, 2.5)))
apply_command!(state, MoveNode(NodeID("Y"), (4.0, 1.5)))
empty!(state.history.undo)

server = dag_studio(state; port = 8091, horizon = 3)
# Or directly from a TemporalDAGSpec:
#   server = dag_studio(spec; horizon = 3)
```

---

### Step 3 — Data falsification & certified LMTP estimation

Pass a `DataFrame` directly to `dag_studio(state, df)` (or upload a CSV inside
the Data panel) to test every d-separation implied by a `:dag` (QR partial
correlations with Benjamini–Hochberg FDR adjustment) and run certificate-gated
`CausalTargeted.jl` LMTP estimation with relative-ESS positivity warnings:

```julia
using DAGMakie, CausalWorkbench, DataFrames, Bonito

server = dag_studio(dag_state, df; port = 8091)
```

Missing values are never silently coerced to `Float64`; handle missingness
explicitly (e.g. via `CausalTargeted.handle_missing_data`) before binding.

---

### Step 4 — Live multi-editor collaboration over Tailscale

To let colleagues edit the **same** live DAG simultaneously from outside your
network—with zero software installation on their side—use the `share=` keyword
on `dag_studio`:

#### One-time Tailscale setup (host machine only)

1. Install and sign in to [Tailscale](https://tailscale.com/download)
   (on macOS: `brew install --cask tailscale`, then open **Tailscale.app**).
2. In your Tailscale Admin Console, enable **MagicDNS** and **HTTPS
   Certificates** (and **Funnel** if you want public links for collaborators
   without Tailscale).

#### Start and stop a shared session directly from Julia

```julia
using DAGMakie, CausalWorkbench, Bonito

# Public HTTPS link via Tailscale Funnel (collaborators need no Tailscale).
# Auto-detects your *.ts.net hostname, generates a ?token= guard, and persists
# edits to JSON after every accepted command:
live = dag_studio(
    state;
    share = :funnel,
    port = 8091,
    horizon = 3,
    persist_path = joinpath(homedir(), "cdcs_shared_room.json"),
)
```

`dag_studio` prints the exact shareable URL (e.g.
`https://<your-host>.<tailnet>.ts.net/?token=cdcs-…`). Visitors without the
token cannot view or edit the room.

- **Choose your visibility mode:**
  - `share = :funnel` — public HTTPS link protected by `?token=` (anyone with
    the link can collaborate in any browser).
  - `share = :serve` — private HTTPS visible only to devices on your tailnet.
  - `share = :local` — shared multi-tab room on `http://127.0.0.1:<port>` (no
    Tailscale required).
  - `share = :none` (default) — private per-tab local studio.
- **Switch everything off cleanly:**
  ```julia
  close(live)
  ```
  `close(live)` stops the Bonito server **and** runs
  `tailscale funnel --https=443 off` (or `serve ... off`) automatically. An
  `atexit` hook also cleans up when the Julia session exits.

---

### Step 5 — Offline Quarto widgets & MCP agent bus

- **Zero-server Quarto chapters:** call
  `export_quarto_widget(state; horizons = 0:4, deltas = -1.0:0.5:1.0)` (or
  `write_quarto_widget("widget.html", state)`) to emit a self-contained
  HTML/SVG/JS widget with precomputed unrollings and sparklines that runs
  offline on GitHub Pages without a Julia server.
- **Agent / script co-modelling:** wrap a state in
  `WorkbenchAgentSession(state; data = df)` and serve all 16 validated tools
  over newline-delimited JSON-RPC 2.0 / MCP via `serve_mcp_stdio(session)`.

See [Architecture](@ref) for how the packages divide the work.

```@docs
dag_studio
evaluate_query
preview_command
```
