## Causal graph studio

```@meta
CurrentModule = DAGMakie
```

Import a graph or construct one with commands. The graph below lets you
compare opening the backdoor path with leaving the collider unconditioned.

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

Open `http://127.0.0.1:8090`. Select a node and use **Condition** to toggle
its inclusion in the conditioning set. Drag to move a node. Hold Shift as
you drag between nodes to add an edge, or hover over the destination to see
its effect before releasing. **Preview do(·)** marks edges that a display
intervention would remove. Each browser session begins with a copy of
`state`. Use **Graph code** to move a session between Julia and the browser.

Loading `CausalInference` enables adjustment and d-separation. Loading
`CausalDynamics` also provides its identification certificate. The displayed
paths reflect the selected conditioning set. The certificate evaluates the
total effect and reports the adjustment set or mediators it found.

Loading `CairoMakie` enables SVG and PDF downloads using the current
positions. Run `close(server)` when finished.

```@docs
dag_studio
evaluate_query
preview_command
```
