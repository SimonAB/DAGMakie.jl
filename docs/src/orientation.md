# Choosing a diagram

```@meta
CurrentModule = DAGMakie
```

This page maps common biological study designs and causal questions to the right
diagram type and `DAGMakie` helper. DAGMakie edits and draws causal diagrams,
and can highlight paths or adjustment sets supplied directly or obtained from
upstream packages.
[CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/) ·
[CausalInference.jl](https://github.com/mschauer/CausalInference.jl)

## Where this package fits

| Task | Typical question | Package |
|------|------------------|---------|
| **Draw assumptions** | How do I communicate my causal assumptions clearly to colleagues and reviewers? | **DAGMakie.jl** (this package) — author with [`@dag`](@ref) |
| **Identify & simulate** | Which covariates must I adjust for (or exclude)? How does the system respond under `do(·)`? | [CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/) — identify on graphs; simulate with [`@scm`](https://simonab.github.io/CausalDynamics.jl/dev/api/scm/) |
| **Estimate effects** | What is the causal effect of shifting an exposure or treatment? | [CausalTargeted.jl](https://simonab.github.io/CausalTargeted.jl/dev/) |
| **Decompose pathways** | How much of an effect acts directly versus through an intermediate mechanism? | [CausalMediation.jl](https://simonab.github.io/CausalMediation.jl/dev/) |

Authoring split: **`@dag`** = structure only (this package); **`@scm`** =
structure + mechanisms (CausalDynamics). Executable and display interventions
share CausalDynamics **`Do`** (`intervene(scm, Do(:X => x))`,
`dagfigure_do_comparison(scm, Do(:X))`). Details:
[Authoring & interchange](guide/authoring.md#when-to-use-dag-versus-causaldynamics-scm) ·
[CDCS design principles](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md).

### Role in the CDCS strata

`DAGMakie.jl` owns **Structural** representation and visual grammar
([`@dag`](@ref), [`DAGState`](@ref), [`dagplot`](@ref), display-only
[`do_surgery`](@ref), and the base [`dag_studio`](@ref)) without running
identification algorithms or statistical estimation. It hands off to
[CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/) for
identification certificates and executable dynamics, and to
[CausalWorkbench.jl](https://simonab.github.io/CausalWorkbench.jl/dev/) for
cross-stratum interactive sessions. For the full **Strata × PCH × Packages**
map, see
[CDCS design principles](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md#strata--pch--packages);
for the conceptual treatment, see the
[CDCS book](https://simonab.github.io/causal-dynamics-book/).

## Reading a causal diagram

In a directed acyclic graph (DAG), nodes represent variables (observed or
unmeasured) and directed arrows (``A \to Y``) represent direct causal influences
(Pearl, 2009; Hernán & Robins, 2020). What is *missing* from a DAG is as
important as what is drawn: omitting an arrow asserts that one variable does not
directly cause another.

`DAGMakie` encodes node and edge roles consistently so readers can scan a
figure without decoding ad-hoc colours (Textor et al., 2016; Cinelli, Forney &
Pearl, 2024):

- **Solid nodes** represent observed variables; **dashed or hollow nodes**
  represent latent (unmeasured) variables.
- **Solid arrows (``\to``)** represent causal effects; **inhibitory terminals
  (``-\!\vert``)** represent declared negative effects (`edge_weights`).
- **Dashed bidirected arcs (``\leftrightarrow``)** represent an unmeasured common
  cause of two variables (`MixedGraph`).
- **Role colouring (`color_by`)** distinguishes exposure, outcome, confounders,
  mediators, and adjustment sets.

## Match your biological question to a diagram

| Study design or biological question | Diagram type | Entry point in `DAGMakie` | Guide / reference |
|-------------------------------------|--------------|---------------------------|-------------------|
| **Three-variable building blocks** (confounder, mediator, collider, chain) | Canonical motif DAG | [`dagplot_confounding`](@ref), [`dagplot_mediation`](@ref), [`dagplot_fork`](@ref), [`dagplot_chain`](@ref), [`dagplot_collider`](@ref) | Pearl (2009); Cinelli, Forney & Pearl (2024). [Getting Started](getting-started.md) |
| **Show which covariates to adjust for** (and which backdoor paths are blocked) | Highlighted backdoor / adjustment DAG | [`dagplot_backdoor`](@ref), [`dagplot_adjustment`](@ref), [`dagplot_smart`](@ref) | Textor et al. (2016). [Causal Analysis](guide/causal.md) |
| **Unmeasured confounding** (e.g. unmeasured genetics or habitat quality affecting both ``A`` and ``Y``) | Mixed graph with bidirected arc (``\leftrightarrow``), frontdoor, IV, or M-bias | [`MixedGraph`](@ref), [`dagplot_confounded`](@ref), [`dagplot_frontdoor`](@ref), [`dagplot_iv_confounded`](@ref), [`dagplot_m_bias`](@ref) | Pearl (2009). [Bidirected Edges](guide/bidirected.md) |
| **Repeated measurements, cohorts, or ecological time series** | Time-indexed unrolled DAG (variables on rows, time on columns) | [`dagplot_temporal`](@ref), [`dagplot_time_indexed`](@ref) | Hernán & Robins (2020). [Skeletons & Time](guide/skeletons_and_time.md) |
| **Feedback loops or reciprocal physiology** (e.g. host–parasite or endocrine feedback) | Cyclic graph (SCC-aware layout) or time-unrolled DAG | [`@dag`](@ref) with `graph_kind = :digraph`, or [`dagplot_temporal`](@ref) | [Basic Plotting](guide/basic.md) |
| **Experimental manipulation or `do(·)` intervention** | Graph surgery (removing incoming arrows to the intervened node) | [`dagplot_do`](@ref), [`dagplot_do_comparison`](@ref), [`do_surgery`](@ref) | Pearl (2009). [Interventions](guide/interventions.md) |
| **Effect modification / interaction or difference-in-differences (DiD)** | Interaction DAG (IDAG) or Single-World Intervention Graph (SWIG) | [`modifier_edge`](@ref), [`dagplot_did_swig`](@ref), [`dagplot_side_by_side`](@ref) | Richardson & Robins (2013). [Visual Grammar](guide/visual_grammar.md) |
| **Discovery output (undirected skeleton / CPDAG)** | Skeleton with undirected and directed edges | [`dagplot_skeleton`](@ref) | [Skeletons & Time](guide/skeletons_and_time.md) |
| **Quantitative path diagram** (showing estimated effects or structural coefficients on arrows) | Edge-labelled DAG | `elabels` + [`structural_edge_labels`](@ref) or [`edge_coefficient_labels`](@ref) | [Getting Started](getting-started.md#edge-labels-structural-parameters) |

## Minimal example: good control vs interventional surgery

A common biological pattern is baseline confounding (``W`` = age/season affecting
parasite load ``A`` and survival ``Y``). Drawing the observational DAG alongside
the `do(A)` surgery graph makes clear why an observational analysis must adjust
for ``W`` whereas a randomised experiment breaks ``W \to A``:

```@example orientation-dagmakie
using CausalDynamics, DAGMakie, CairoMakie

model = @dag begin
    W → A → Y
    W → Y
end

fig = dagplot_do_comparison(
    derive_graph(model).graph, Do(:A);
    labels = ["W", "A", "Y"],  # declaration order
    titles = ("Observational (adjust W)", "Experimental do(A)"),
)
fig
```

## References

- Cinelli, C., Forney, A., & Pearl, J. (2024). A crash course in good and bad controls. *Sociological Methods & Research*, *53*(3), 1071–1104. [doi:10.1177/00491241221099552](https://doi.org/10.1177/00491241221099552)
- Hernán, M. A., & Robins, J. M. (2020). *Causal Inference: What If*. Chapman & Hall/CRC.
- Pearl, J. (2009). *Causality: Models, Reasoning, and Inference* (2nd ed.). Cambridge University Press.
- Richardson, T. S., & Robins, J. M. (2013). Single world intervention graphs (SWIGs): A unification of the counterfactual and graphical approaches to causality. [CSSS Working Paper 128](https://csss.uw.edu/files/working-papers/2013/wp128.pdf)
- Textor, J., van der Zander, B., Gilthorpe, M. S., Liśkiewicz, M., & Ellison, G. T. H. (2016). Robust causal inference using directed acyclic graphs: the R package 'dagitty'. *International Journal of Epidemiology*, *45*(6), 1887–1894. [doi:10.1093/ije/dyw341](https://doi.org/10.1093/ije/dyw341)

## Next steps

- Executable motif and styling examples: [Getting Started](getting-started.md).
- Role colouring and adjustment highlighting: [Causal Analysis](guide/causal.md).
- Time-indexed grids and interval glyphs: [Skeletons & Time](guide/skeletons_and_time.md).
- Visual grammar for interactions and DiD SWIGs: [Visual Grammar](guide/visual_grammar.md).
