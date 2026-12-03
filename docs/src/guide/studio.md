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

Import a graph from DAGitty or Julia, or start from an empty `DAGState()`. The
example below opens an M-bias DAG so you can compare leaving the collider
unconditioned against conditioning on it:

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
server = dag_studio(state; port = 8090)
```

Open `http://127.0.0.1:8090`. Each browser tab receives its own isolated copy
of `state`. Run `close(server)` when finished.

#### Interactive editing

- **Nodes:** click **Add node** then click the canvas (new nodes receive short
  sequential IDs `n1`, `n2`, …). Drag any node to move it without re-running
  identification. Select a node to rename it or toggle **Exposure**,
  **Outcome**, **Condition**, **Latent**, or **Preview do(·)**.
- **Edges:** choose **Directed edge**, **Directed (lag 1)**,
  **Directed (lag 2)**, or **Bidirected edge** in the toolbar, hold `Shift`,
  and drag between nodes. Hovering over a destination previews the
  identification impact before committing. Reciprocal directed edges curve
  cleanly apart, and clicking an edge (using its wide invisible hitbox) selects
  it.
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
  their incoming edges non-destructively (graph surgery ``G_{\overline{W}}``)
  and updates both path highlighting and adjustment sets live.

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
- **do(·) severed** (faded dashed edges): incoming edges removed under
  **Preview do(·)**.

#### Code round-trip and figure export

Open **Graph code** to inspect or edit the graph as **Julia** (default) or
**DAGitty** syntax and apply changes back to the canvas. Julia retains the
selected target estimand; DAGitty import starts with the total effect. Loading
`CairoMakie` enables one-click **SVG** and **PDF** downloads preserving the
exact canvas layout.

---

### Step 2 — Temporal unrolling & executable dynamics (`CausalWorkbench`)

Loading `CausalWorkbench` alongside `DAGMakie` extends `dag_studio(...)` via
multiple dispatch. Passing a `:digraph` state (or a
`CausalDynamics.TemporalDAGSpec`) automatically mounts the **Time-Scrubber**
(``t = 0 \dots T``), obstacle-avoiding unrolled layout, longitudinal feedback
diagnostics, and **Executable dynamics & shared-`U` counterfactuals** sparklines:

```julia
using DAGMakie, CausalDynamics, CausalWorkbench, Bonito

state = DAGState(; graph_kind = :digraph)
apply_command!(state, AddNode(NodeID("G"), "Genotype"; position = (0.0, 3.0),
    metadata = Dict(
        :temporal_support => :global,
        :value_representation => :attribute,
        :referent_id => :host,
    )))
apply_command!(state, AddNode(NodeID("A"), "Treatment"; position = (0.0, 1.5),
    metadata = Dict(:temporal_support => :pointwise, :value_representation => :event)))
apply_command!(state, AddNode(NodeID("L"), "ImmuneState"; position = (2.0, 2.5),
    metadata = Dict(
        :temporal_support => :pointwise,
        :value_representation => :state,
        :mechanism => NodeMechanism(
            intercept = 0.2,
            weights = Dict(:G => 0.4, :A => 0.5, :Y => 0.6),
            noise_sd = 0.3,
            link = :linear,
        ),
    )))
apply_command!(state, AddNode(NodeID("Y"), "Burden"; position = (4.0, 1.5),
    metadata = Dict(
        :temporal_support => :pointwise,
        :value_representation => :interval_summary,
        :mechanism => NodeMechanism(
            intercept = 1.5,
            weights = Dict(:A => -0.8, :L => -0.7),
            noise_sd = 0.3,
            link = :softplus,
        ),
    )))
apply_command!(state, AddEdge(NodeID("G"), NodeID("L"); lag = 0))
apply_command!(state, AddEdge(NodeID("A"), NodeID("L"); lag = 0))
apply_command!(state, AddEdge(NodeID("A"), NodeID("Y"); lag = 0))
apply_command!(state, AddEdge(NodeID("L"), NodeID("Y"); lag = 0))
apply_command!(state, AddEdge(NodeID("Y"), NodeID("L"); lag = 1))
apply_command!(state, SetQuery(DAGQuery(exposure = [NodeID("A")], outcome = [NodeID("Y")])))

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

See [Roadmap](@ref) for the full ecosystem architecture.

```@docs
dag_studio
evaluate_query
preview_command
```
