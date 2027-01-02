# SPDX-License-Identifier: MIT

const _STUDIO_ENHANCER = Ref{Any}(nothing)

"""
    dag_studio(state::DAGState=DAGState(); port=8090, panels=Function[],
        title="Causal DAG Studio", observation=nothing, observation_monochrome=false, kwargs...)

Serve an editable SVG diagram at `http://127.0.0.1:port` and return the
Bonito server (or a `SharedWorkbenchHandle` when `share` is active via
`CausalWorkbench`). Load `Bonito` to activate the editor (including browser
2× PNG export), `CairoMakie` for SVG and PDF downloads, and `CausalWorkbench`
for temporal unrolling, executable dynamics, data falsification, and live
Tailscale sharing (`share = :funnel`). Close the returned handle with
`close(server)`.

For a local observation view, pass `observation = Dict(id => (; role, status,
selected))`, keyed by [`NodeID`](@ref). `status` and `selected` are optional.
See [`observation_style`](@ref) for the supported values. The annotations
apply to the browser canvas for the supplied graph and clear when a new graph
is imported. Use `observation_monochrome=true` to read the display by labels
and outlines alone.
"""
function dag_studio(
    state::DAGState = DAGState();
    port::Int = 8090,
    panels = Function[],
    title::AbstractString = "Causal DAG Studio",
    observation = nothing,
    observation_monochrome::Bool = false,
    kwargs...,
)
    observation_options = observation === nothing ? (;) : (; observation, observation_monochrome)
    enhancer = _STUDIO_ENHANCER[]
    if enhancer !== nothing && (!isempty(kwargs) || isempty(panels))
        return enhancer(state; port, panels, title, observation_options..., kwargs...)
    end
    isempty(kwargs) || throw(ArgumentError(
        "Unsupported dag_studio keyword(s): $(join(keys(kwargs), ", ")). " *
        "Load CausalWorkbench for `horizon`, `data`, or `share`.",
    ))
    return _dag_studio(Val(:bonito), state, port; panels, title, observation_options...)
end

_dag_studio(::Val, state, port; kwargs...) = throw(ArgumentError("Load Bonito before starting DAG Studio."))
_studio_export(::Val, state, format) = throw(ArgumentError("Load CairoMakie to export a figure."))
