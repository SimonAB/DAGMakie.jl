# DAGMakie.jl

[![CI](https://github.com/SimonAB/DAGMakie.jl/actions/workflows/CI.yml/badge.svg)](https://github.com/SimonAB/DAGMakie.jl/actions/workflows/CI.yml)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.21703327.svg)](https://doi.org/10.5281/zenodo.21703327)
[![Docs](https://img.shields.io/badge/docs-dev-blue.svg)](https://simonab.github.io/DAGMakie.jl/dev/)
[![codecov](https://codecov.io/gh/SimonAB/DAGMakie.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/SimonAB/DAGMakie.jl)
[![Aqua QA](https://raw.githubusercontent.com/JuliaTesting/Aqua.jl/master/badge.svg)](https://github.com/JuliaTesting/Aqua.jl)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

Part of the [Causal Dynamics of Complex Systems (CDCS)](https://simonab.github.io/cdcs/) Julia package ecosystem. An early draft of [*Causal Dynamics of Complex Systems*](https://simonab.github.io/causal-dynamics-book/) uses the packages as a pedagogical implementation.

DAGMakie draws causal diagrams with Makie, building on [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl). It covers static graphs, temporal unrollings, path highlighting, display-only interventions, and the browser DAG Studio. Identification is delegated to upstream causal packages. Diagram conventions, styling, and the API live in the [documentation](https://simonab.github.io/DAGMakie.jl/dev/).

**Design principles:** [DESIGN.md](DESIGN.md) · [BOUNDARIES.md](BOUNDARIES.md) · [ecosystem](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md)

> On the Julia **General** registry (`Pkg.add("DAGMakie")`). Requires Julia **1.13+**.

## Installation

```julia
using Pkg
Pkg.add("DAGMakie")
Pkg.add("CairoMakie")
```

From a local clone:

```julia
Pkg.develop(path="path/to/DAGMakie.jl")
```

With CausalDynamics in the same project, use registry GraphMakie **0.6.6** and CausalInference **≥0.19.4**.

API changes are listed in [CHANGELOG.md](CHANGELOG.md).

## Quick start

```julia
using DAGMakie, CairoMakie

model = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end

fig, ax, p = dagplot(model)
```

Further walk-throughs are in [Getting started](https://simonab.github.io/DAGMakie.jl/dev/getting-started/).

## Documentation

- [Documenter site](https://simonab.github.io/DAGMakie.jl/dev/)
- [Getting started](https://simonab.github.io/DAGMakie.jl/dev/getting-started/)
- [Authoring and interchange](https://simonab.github.io/DAGMakie.jl/dev/guide/authoring/)
- [DAG Studio](https://simonab.github.io/DAGMakie.jl/dev/guide/studio/)
- [References](https://simonab.github.io/DAGMakie.jl/dev/references/)
- [CDCS book](https://simonab.github.io/causal-dynamics-book/)

## Acknowledgements

Developed in the [CDCS Julia package set](https://github.com/SimonAB/causal-dynamics-book/tree/main/packages). Maintainer: [Simon A. Babayan](https://orcid.org/0000-0002-4949-1117).

Plotting builds on [Makie.jl](https://github.com/MakieOrg/Makie.jl) and [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl). Closest R companions are [dagitty](https://cran.r-project.org/package=dagitty) and [ggdag](https://cran.r-project.org/package=ggdag).

## Related literature

Selected sources for the diagram conventions are listed below. The full list is in [References](https://simonab.github.io/DAGMakie.jl/dev/references/).

- Pearl (2009). *Causality* (2nd ed.). Cambridge University Press — structural diagrams and display-only `do(·)` surgery
- Textor, van der Zander, Gilthorpe, Liśkiewicz & Ellison (2016). Robust causal inference using directed acyclic graphs: the R package ‘dagitty’. *International Journal of Epidemiology*. [doi:10.1093/ije/dyw341](https://doi.org/10.1093/ije/dyw341)
- Cinelli, Forney & Pearl (2024). A crash course in good and bad controls. *Sociological Methods & Research*. [doi:10.1177/00491241221099552](https://doi.org/10.1177/00491241221099552)
- Richardson & Robins (2013). Single world intervention graphs. [CSSS Working Paper 128](https://csss.uw.edu/files/working-papers/2013/wp128.pdf)

## License

MIT License — see [LICENSE](LICENSE).

## Citation

See [CITATION.cff](CITATION.cff) or:

```bibtex
@software{dagmakie2026,
  author = {Babayan, Simon A.},
  title  = {DAGMakie.jl: DAG visualisation for causal diagrams in Julia},
  year   = {2026},
  doi    = {10.5281/zenodo.21703327},
  url    = {https://github.com/SimonAB/DAGMakie.jl}
}
```
