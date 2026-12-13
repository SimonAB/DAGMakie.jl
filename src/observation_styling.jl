# SPDX-License-Identifier: MIT

const _OBSERVATION_ROLES = (
    outcome = (; color = "#f5d88c", label = "Outcome before recording"),
    auxiliary = (; color = "#c5e2f6", label = "Auxiliary measurement"),
    recording = (; color = "#e1e4e8", label = "Recording decision"),
    record = (; color = "#c5e2f6", label = "Reference record"),
)

const _OBSERVATION_STATUSES = (
    recorded = (; symbol = "●", label = "Recorded", stroke = "#245a85"),
    missing = (; symbol = "×", label = "Missing", stroke = "#96394c"),
    structural = (; symbol = "◆", label = "Observed by design", stroke = "#2a725f"),
)

"""
    observation_style(role; status=nothing, selected=false, monochrome=false)

Return a node's observation display style. Choose `role` from `:outcome`
(before recording), `:auxiliary`, `:recording`, and `:record`. Optional
`status` denotes a `:recorded`, `:missing`, or `:structural` (observed by
design) position. A selected visit has a heavier outline and a bracketed
label in the Studio and the plotting recipe.

Use the returned `color`, `strokecolor`, and `strokewidth` as explicit node styles and
append `suffix` (the status symbol, if any) to the node label. The result
also provides `role_label` and `status_label` for a legend or accessible
description. The style carries no graph or temporal semantics.
"""
function observation_style(
    role::Symbol;
    status::Union{Nothing, Symbol} = nothing,
    selected::Bool = false,
    monochrome::Bool = false,
)
    haskey(_OBSERVATION_ROLES, role) || throw(ArgumentError("Unknown observation role $(repr(role))."))
    role_style = _OBSERVATION_ROLES[role]
    status_style = if status === nothing
        (; symbol = "", label = "", stroke = "#485464")
    else
        haskey(_OBSERVATION_STATUSES, status) || throw(ArgumentError("Unknown observation status $(repr(status))."))
        _OBSERVATION_STATUSES[status]
    end
    return (;
        color = monochrome ? "#ffffff" : role_style.color,
        strokecolor = monochrome ? "#303030" : status_style.stroke,
        strokewidth = selected ? 3.5 : 1.5,
        suffix = isempty(status_style.symbol) ? "" : " " * status_style.symbol,
        role_label = role_style.label,
        status_label = status_style.label,
        selected,
    )
end

function _observation_view(state::DAGState, observation, monochrome::Bool)
    observation === nothing && return nothing
    observation isa AbstractDict || throw(ArgumentError("Pass observation styles as a dictionary keyed by NodeID."))
    return Dict(map(collect(observation)) do (id, style)
        id isa NodeID && haskey(state.semantics.nodes, id) ||
            throw(ArgumentError("Unknown observation node ID $(repr(id))."))
        style isa NamedTuple && haskey(style, :role) ||
            throw(ArgumentError("Each observation node needs a named tuple containing `role`."))
        id.value => observation_style(style.role;
            status = get(style, :status, nothing),
            selected = get(style, :selected, false),
            monochrome,
        )
    end)
end

function _observation_palette(monochrome::Bool)
    roles = Dict(
        role => observation_style(role; monochrome) for role in keys(_OBSERVATION_ROLES)
    )
    statuses = Dict(
        status => observation_style(:record; status, monochrome) for status in keys(_OBSERVATION_STATUSES)
    )
    selected_width = observation_style(:record; selected = true, monochrome).strokewidth
    return (; roles, statuses, selected_width)
end
