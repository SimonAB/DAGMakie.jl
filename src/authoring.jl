# SPDX-License-Identifier: MIT

const _DAG_AUTHORING_ROLES = (:exposure, :outcome, :conditioning, :latent)

"""
    @dag begin … end

Build an editable [`DAGState`](@ref) from directed arrows and query roles.
Use bare names or literal strings for nodes. A name on its own declares a
node without adding an edge, and arrows introduce their endpoints on first
use. The same label refers to the same node throughout the block. Each role
may be set once to an existing node name, a tuple of names, or a vector of names.
[`evaluate_query`](@ref) checks whether those assignments support the
requested causal query.

Use `→` or `->` in an arrow chain. Labels supply the node IDs, all nodes start
with the `Observed` display type, and positions come from the standard graph
layout. The `latent` query role explicitly declares which nodes are latent
for the query. [`RenameNode`](@ref) updates the ID and its references when the
label yields a different ID. [`inspect_model`](@ref) reports the resulting state.

Prefer `@dag` for **structure-only** work (identification, roles, interchange,
figures). For Pearl-style structural equations, simulation, and `do(·)`, use
CausalDynamics `@scm` instead (see the authoring guide).

```julia
state = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end
```
"""
macro dag(block)
    Meta.isexpr(block, :block) || throw(ArgumentError("@dag expects a begin … end block."))
    labels = String[]
    declared = Set{String}()
    arrows = Tuple{String,String}[]
    roles = Dict{Symbol,Tuple}()

    for statement in block.args
        statement isa LineNumberNode && continue
        if statement isa Union{Symbol,String}
            label = _dag_authoring_label(statement)
            label in declared && throw(ArgumentError("Duplicate node declaration $(repr(label))."))
            push!(declared, label)
            push!(labels, label)
        elseif Meta.isexpr(statement, :(=), 2)
            role, value = statement.args
            role isa Symbol || throw(ArgumentError("A @dag query role must be a bare name."))
            role in _DAG_AUTHORING_ROLES ||
                throw(ArgumentError("Unknown @dag query role $(repr(role))."))
            haskey(roles, role) && throw(ArgumentError("Query role $role is already declared."))
            names = Meta.isexpr(value, (:tuple, :vect)) ? value.args : (value,)
            roles[role] = Tuple(_dag_authoring_label(name) for name in names)
        else
            chain = _dag_authoring_chain(statement)
            append!(labels, chain)
            append!(arrows, zip(chain, Iterators.drop(chain, 1)))
        end
    end

    query_roles = NamedTuple{_DAG_AUTHORING_ROLES}(
        Tuple(get(roles, role, ()) for role in _DAG_AUTHORING_ROLES),
    )
    return :(_authored_dag($(QuoteNode(Tuple(unique!(labels)))),
                          $(QuoteNode(Tuple(arrows))), $(QuoteNode(query_roles))))
end

function _dag_authoring_label(value)
    value isa Union{Symbol,String} ||
        throw(ArgumentError("A @dag node name must be a bare name or literal string."))
    return _validate_label(String(value))
end

function _dag_authoring_arrow(expr)
    if Meta.isexpr(expr, :call, 3) && expr.args[1] === :→
        return (expr.args[2], expr.args[3])
    elseif Meta.isexpr(expr, :->, 2)
        src, body = expr.args
        # Julia wraps the right-hand side of ASCII arrows in a function body.
        if Meta.isexpr(body, :block, 2) && body.args[1] isa LineNumberNode
            return (src, body.args[2])
        end
    end
    return nothing
end

function _dag_authoring_chain(statement)
    labels = String[]
    arrow = _dag_authoring_arrow(statement)
    while arrow !== nothing
        source, target = arrow
        source isa Union{Symbol,String} || break
        push!(labels, _dag_authoring_label(source))
        if target isa Union{Symbol,String}
            push!(labels, _dag_authoring_label(target))
            return labels
        end
        arrow = _dag_authoring_arrow(target)
    end
    throw(ArgumentError("Expected a node name, an arrow chain of literal node names, or a query role."))
end

function _authored_dag(labels, arrows, query_roles)
    state = DAGState()
    for label in labels
        apply_command!(state, AddNode(NodeID(label), label))
    end
    for (source, target) in arrows
        apply_command!(state, AddEdge(NodeID(source), NodeID(target)))
    end
    roles = map(names -> NodeID[NodeID(name) for name in names], query_roles)
    apply_command!(state, SetQuery(DAGQuery(; roles...)))

    if !isempty(labels)
        graph = derive_graph(state).graph
        positions = compute_graph_layout(graph).positions
        for (id, position) in zip(state.semantics.order, positions)
            apply_command!(state, MoveNode(id, (Float64(position[1]), Float64(position[2]))))
        end
    end
    empty!(state.history.undo)
    return state
end

"""
    inspect_model(state::DAGState) -> NamedTuple

Read the current graph kind, nodes, edges and query as an independent report.
Node entries include the recorded metadata values for `temporal_support`,
`referent_id` and `value_representation`, with `nothing` for missing values.
The `authoring_defaults` entry describes the rules of [`@dag`](@ref).
The report marks provenance as `:untracked` because editable states record
current values without recording which ones came from individual declarations.

```julia
report = inspect_model(@dag begin
    grazing → recruitment
    exposure = grazing
    outcome = recruitment
end)
report.query.exposure
```
"""
function inspect_model(state::DAGState)
    nodes = map(state.semantics.order) do id
        node = node_state(state, id)
        metadata = node.metadata
        return (;
            node.id, node.label, node.node_type, node.position, metadata,
            temporal_support=get(metadata, :temporal_support, nothing),
            referent_id=get(metadata, :referent_id, nothing),
            value_representation=get(metadata, :value_representation, nothing),
        )
    end
    query = state.query
    return (;
        graph_kind=state.semantics.graph_kind,
        nodes,
        edges=deepcopy(state.semantics.edges),
        query=(;
            exposure=copy(query.exposure),
            outcome=copy(query.outcome),
            conditioning=copy(query.conditioning),
            latent=copy(query.latent),
            intervention_preview=copy(query.intervention_preview),
            query.estimand,
        ),
        provenance=:untracked,
        authoring_defaults=(;
            graph_kind=:dag, node_id=:label, node_type=Observed, edge_type=Directed,
            lag=nothing, layout=:automatic, estimand=:total,
        ),
    )
end
