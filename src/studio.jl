# SPDX-License-Identifier: MIT

const _STUDIO_ENHANCER = Ref{Any}(nothing)

"""
    dag_studio(state::DAGState=DAGState(); port=8090, panels=Function[], title="Causal DAG Studio", kwargs...)

Serve an editable SVG diagram at `http://127.0.0.1:port` and return the
Bonito server (or a `SharedWorkbenchHandle` when `share` is active via
`CausalWorkbench`). Load `Bonito` to activate the editor, `CairoMakie` for SVG
and PDF downloads, and `CausalWorkbench` for temporal unrolling, executable
dynamics, data falsification, and live Tailscale sharing (`share = :funnel`).
Close the returned handle with `close(server)`.
"""
function dag_studio(
    state::DAGState = DAGState();
    port::Int = 8090,
    panels = Function[],
    title::AbstractString = "Causal DAG Studio",
    kwargs...,
)
    enhancer = _STUDIO_ENHANCER[]
    if enhancer !== nothing && (!isempty(kwargs) || isempty(panels))
        return enhancer(state; port, panels, title, kwargs...)
    end
    isempty(kwargs) || throw(ArgumentError(
        "Unsupported dag_studio keyword(s): $(join(keys(kwargs), ", ")). " *
        "Load CausalWorkbench for `horizon`, `data`, or `share`.",
    ))
    return _dag_studio(Val(:bonito), state, port; panels, title)
end

_dag_studio(::Val, state, port; kwargs...) = throw(ArgumentError("Load Bonito before starting DAG Studio."))
_studio_export(::Val, state, format) = throw(ArgumentError("Load CairoMakie to export a figure."))
