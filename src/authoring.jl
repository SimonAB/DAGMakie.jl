# SPDX-License-Identifier: MIT

const _DAG_AUTHORING_ROLES = _DAG_QUERY_ROLES

struct _DagEndpoint
    label::String
    offset::Union{Nothing, Int}
end

struct _DagArrow
    src::String
    dst::String
    lag::Union{Nothing, Int}
    bidirected::Bool
end

"""
    @dag begin … end
    @dag \"\"\" … \"\"\"

Build an editable [`DAGState`](@ref) from directed / bidirected arrows and
query roles. Use bare names or literal strings for nodes. A name on its own
declares a node without adding an edge, and arrows introduce their endpoints
on first use. The same label refers to the same node throughout the block.
Each role (`exposure`, `outcome`, `conditioning`, `latent`,
`intervention_preview`) may be set once to an existing node name, a tuple of
names, or a vector of names. Set `estimand = :total`, `:direct`, or `:indirect`
(defaults to `:total`). [`evaluate_query`](@ref) checks whether those assignments
support the requested causal query.

The usual surface is `@dag begin … end` — clearer for reading and teaching.
Both forms accept the **same** declaration language. The optional string form
exists mainly for pasting DAGitty's three-character `<->` (not a Julia
operator); prefer Unicode `↔` or ASCII `<-->` in the block form.

Use `→` or `->` in a directed arrow chain. Bidirected confounding arcs:

- Unicode `↔` in `begin … end` (preferred)
- ASCII `<-->` in `begin … end` (Julia parses this as an operator; `<->` does not)
- ASCII `bidirected(X, Y)` in either form
- DAGitty `<->` in the string form only (rewritten to `↔`)

Labels supply the node IDs, all nodes start with the `Observed` display type,
and positions come from the standard graph layout. The `latent` query role
explicitly declares which nodes are latent for the query. [`RenameNode`](@ref)
updates the ID and its references when the label yields a different ID.
[`inspect_model`](@ref) reports the resulting state. Full `dag { … }` DAGitty
documents stay on [`from_dagitty`](@ref).

Time-indexed endpoints write discrete-time structure in SSM form. `H(t) → S(t)`
is a same-step edge (`lag = 0`); `H(t) → H(t+1)` and `S(t) → H(t+1)` are lag-1
edges. A positive lag implies `:digraph`. Declare `graph_kind = :digraph` inside
the block to retain a directed graph even without a positive lag. Offsets must use
the literal index `t`, optionally plus or minus a non-negative integer literal
(`t+1`, `t-1`). Bare names and time-indexed names must not be mixed on one
arrow. Time indices set **edge lag only**; node `temporal_support` and related
metadata remain explicit scientific declarations via commands. Bidirected
edges cannot carry a lag and must not be mixed into a directed chain.

Prefer `@dag` for **structure-only** work (identification, roles, interchange,
figures). For Pearl-style structural equations, simulation, and `do(·)`, use
CausalDynamics `@scm` instead (see the authoring guide). Bidirected arcs are
the MAG / DAGitty shorthand for an unmeasured common cause; executable SCMs
should introduce an explicit latent instead.

```julia
state = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end

confounded = @dag begin
    X → Y
    X ↔ Y          # or ASCII: X <--> Y
    exposure = X
    outcome = Y
end

feedback = @dag begin
    R(t) → H(t) → S(t)
    R(t) → S(t)
    H(t) → H(t+1)
    S(t) → S(t+1)
    S(t) → H(t+1)
    exposure = H
    outcome = S
end
```
"""
macro dag(input)
    block = _dag_authoring_input_block(input)
    parsed = _parse_dag_block(block)
    return :(_authored_dag($(QuoteNode(parsed.labels)),
                          $(QuoteNode(parsed.arrows)),
                          $(QuoteNode(parsed.query_roles)),
                          $(QuoteNode(parsed.graph_kind)),
                          $(QuoteNode(parsed.estimand))))
end

"""Resolve `@dag` input to a `:block` expression (string form rewrites `<->`)."""
function _dag_authoring_input_block(input)
    if input isa AbstractString
        return _dag_authoring_block_from_string(String(input))
    elseif Meta.isexpr(input, :block)
        return input
    end
    throw(ArgumentError(
        "@dag expects a begin … end block or a string body (block form: `↔` / `<-->`; string form also accepts DAGitty `<->`).",
    ))
end

const _DAG_ASCII_BIDIRECTED_RE =
    r"\"\"\"(?:\\[\s\S]|[^\"\\]+|\"(?!\"\"))*+\"\"\"|\"(?:\\[\s\S]|[^\"\\]+)*+\"|<->"

"""Rewrite DAGitty `<->` to Unicode `↔`, skipping `"…"` and `\"\"\"…\"\"\"` literals."""
_dag_rewrite_ascii_bidirected(text::AbstractString) =
    replace(text, _DAG_ASCII_BIDIRECTED_RE => m -> m == "<->" ? "↔" : m)

"""Parse a string `@dag` body into a `:block` after rewriting `<->`."""
function _dag_authoring_block_from_string(text::AbstractString)
    rewritten = _dag_rewrite_ascii_bidirected(text)
    body = strip(rewritten)
    isempty(body) && throw(ArgumentError("@dag string body is empty."))
    if occursin(r"(?i)^\s*dag\s*(\{|[\p{L}_])", body)
        throw(ArgumentError(
            "Full DAGitty `dag { … }` documents belong to from_dagitty; `@dag \"\"\"…\"\"\"` uses the same declaration language as `@dag begin … end` (arrows, roles, timed endpoints).",
        ))
    end
    source = occursin(r"^begin\b", body) ? body : "begin\n$body\nend"
    expr = try
        Meta.parse(source)
    catch err
        throw(ArgumentError("Could not parse @dag string body: $(sprint(showerror, err))"))
    end
    Meta.isexpr(expr, :block) || throw(ArgumentError(
        "@dag string body must parse to a begin … end block.",
    ))
    return expr
end

"""Parse a `@dag` `:block` into the typed IR `(; labels, arrows, query_roles, graph_kind, estimand)`."""
function _parse_dag_block(block)
    Meta.isexpr(block, :block) || throw(ArgumentError("@dag expects a begin … end block."))
    labels = String[]
    declared = Set{String}()
    arrows = _DagArrow[]
    roles = Dict{Symbol, Tuple}()
    graph_kind = nothing
    estimand = nothing

    statements = Any[]
    for raw in block.args
        raw isa LineNumberNode && continue
        # Julia parses a string-literal node followed by an assignment/expression as Core.@doc.
        if Meta.isexpr(raw, :macrocall, 4) &&
           raw.args[1] == GlobalRef(Core, Symbol("@doc")) &&
           raw.args[3] isa AbstractString
            push!(statements, raw.args[3], raw.args[4])
        else
            push!(statements, raw)
        end
    end

    for statement in statements
        statement isa LineNumberNode && continue
        if statement isa Union{Symbol, AbstractString} || _dag_authoring_is_timed_call(statement)
            label = _dag_authoring_endpoint(statement).label
            label in declared && throw(ArgumentError("Duplicate node declaration $(repr(label))."))
            push!(declared, label)
            push!(labels, label)
        elseif Meta.isexpr(statement, :(=), 2)
            role, value = statement.args
            role isa Symbol || throw(ArgumentError("A @dag query role must be a bare name."))
            if role === :graph_kind
                isnothing(graph_kind) || throw(ArgumentError("Duplicate graph_kind declaration."))
                value isa QuoteNode && value.value in (:dag, :digraph) ||
                    throw(ArgumentError("graph_kind must be the literal :dag or :digraph."))
                graph_kind = value.value
                continue
            elseif role === :estimand
                isnothing(estimand) || throw(ArgumentError("Duplicate estimand declaration."))
                value isa QuoteNode && value.value in _DAG_QUERY_ESTIMANDS ||
                    throw(ArgumentError("estimand must be the literal :total, :direct, or :indirect."))
                estimand = value.value
                continue
            end
            role in _DAG_AUTHORING_ROLES ||
                throw(ArgumentError("Unknown @dag query role $(repr(role))."))
            haskey(roles, role) && throw(ArgumentError("Query role $role is already declared."))
            names = Meta.isexpr(value, (:tuple, :vect)) ? value.args : (value,)
            roles[role] = Tuple(_dag_authoring_endpoint(name).label for name in names)
        else
            bidirected = _dag_authoring_bidirected(statement)
            if bidirected !== nothing
                source, target = bidirected
                push!(labels, source.label, target.label)
                push!(arrows, _dag_authoring_bidirected_edge(source, target))
            else
                chain = _dag_authoring_chain(statement)
                for endpoint in chain
                    push!(labels, endpoint.label)
                end
                for i in 1:(length(chain) - 1)
                    push!(arrows, _dag_authoring_edge(chain[i], chain[i + 1]))
                end
            end
        end
    end

    query_roles = NamedTuple{_DAG_AUTHORING_ROLES}(
        Tuple(get(roles, role, ()) for role in _DAG_AUTHORING_ROLES),
    )
    timed = any(arrow -> something(arrow.lag, 0) > 0, arrows)
    timed && graph_kind === :dag && throw(ArgumentError("Positive lags require graph_kind = :digraph."))
    return (; labels = Tuple(unique!(labels)), arrows = Tuple(arrows), query_roles,
            graph_kind = something(graph_kind, timed ? :digraph : :dag),
            estimand = something(estimand, :total))
end

function _dag_authoring_label(value)
    value isa Union{Symbol, AbstractString} ||
        throw(ArgumentError("A @dag node name must be a bare name or literal string."))
    return _validate_label(String(value))
end

function _dag_authoring_time_offset(expr)
    expr === :t && return 0
    if Meta.isexpr(expr, :call, 3) && expr.args[1] in (:+, :-) &&
            expr.args[2] === :t && expr.args[3] isa Integer && !(expr.args[3] isa Bool)
        step = Int(expr.args[3])
        step >= 0 || throw(ArgumentError(
            "A @dag time offset must use a non-negative integer literal, got $(repr(expr)).",
        ))
        return expr.args[1] === :+ ? step : -step
    end
    return nothing
end

_dag_authoring_is_timed_call(expr) =
    Meta.isexpr(expr, :call, 2) &&
    expr.args[1] isa Union{Symbol, AbstractString} &&
    _dag_authoring_time_offset(expr.args[2]) !== nothing

"""Parse a bare name, string, or timed call `Name(t±k)` into a `_DagEndpoint`."""
function _dag_authoring_endpoint(expr)
    if expr isa Union{Symbol, AbstractString}
        return _DagEndpoint(_dag_authoring_label(expr), nothing)
    end
    if Meta.isexpr(expr, :call, 2) && expr.args[1] isa Union{Symbol, AbstractString}
        offset = _dag_authoring_time_offset(expr.args[2])
        offset !== nothing && return _DagEndpoint(_dag_authoring_label(expr.args[1]), offset)
    end
    throw(ArgumentError(
        "A @dag endpoint must be a bare name, literal string, or timed form such as `H(t)` / `H(t+1)` (invalid endpoint).",
    ))
end

function _dag_authoring_edge(source::_DagEndpoint, target::_DagEndpoint)
    timed = source.offset !== nothing || target.offset !== nothing
    if !timed
        return _DagArrow(source.label, target.label, nothing, false)
    end
    source.offset !== nothing && target.offset !== nothing || throw(ArgumentError(
        "Time-indexed @dag arrows cannot mix bare names with timed endpoints.",
    ))
    lag = target.offset - source.offset
    lag >= 0 || throw(ArgumentError(
        "A @dag time-indexed arrow must not run backwards in time (got lag $lag).",
    ))
    return _DagArrow(source.label, target.label, lag, false)
end

function _dag_authoring_bidirected_edge(source::_DagEndpoint, target::_DagEndpoint)
    (source.offset === nothing && target.offset === nothing) || throw(ArgumentError(
        "Bidirected @dag edges cannot be time-indexed (no lag on ↔).",
    ))
    source.label == target.label && throw(ArgumentError(
        "A bidirected @dag edge cannot connect a node to itself.",
    ))
    return _DagArrow(source.label, target.label, nothing, true)
end

const _DAG_AUTHORING_BIDIRECTED_OPS = (:(↔), :(<-->))

function _dag_authoring_bidirected_pair(expr)
    Meta.isexpr(expr, :call, 3) || return nothing
    op = expr.args[1]
    if op in _DAG_AUTHORING_BIDIRECTED_OPS
        return (expr.args[2], expr.args[3], "`X ↔ Y` or `X <--> Y`")
    elseif op === :bidirected
        return (expr.args[2], expr.args[3], "`bidirected(X, Y)`")
    end
    return nothing
end

_dag_authoring_is_bidirected(expr) = _dag_authoring_bidirected_pair(expr) !== nothing

_dag_authoring_is_nested_edge(expr) =
    _dag_authoring_arrow(expr) !== nothing || _dag_authoring_is_bidirected(expr)

"""Return `(left, right)` endpoints for a binary bidirected statement, or `nothing`."""
function _dag_authoring_bidirected(statement)
    pair = _dag_authoring_bidirected_pair(statement)
    pair === nothing && return nothing
    left, right, form = pair
    (_dag_authoring_is_nested_edge(left) || _dag_authoring_is_nested_edge(right)) &&
        throw(ArgumentError("Bidirected @dag edges must be binary ($form), not mixed chains."))
    return (_dag_authoring_endpoint(left), _dag_authoring_endpoint(right))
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
    endpoints = _DagEndpoint[]
    arrow = _dag_authoring_arrow(statement)
    while arrow !== nothing
        source, target = arrow
        (_dag_authoring_is_bidirected(source) || _dag_authoring_is_bidirected(target)) &&
            throw(ArgumentError("Directed @dag chains cannot include bidirected edges (↔ / <-->)."))
        push!(endpoints, _dag_authoring_endpoint(source))
        next = _dag_authoring_arrow(target)
        if next === nothing
            push!(endpoints, _dag_authoring_endpoint(target))
            return endpoints
        end
        arrow = next
    end
    throw(ArgumentError(
        "Expected a node name, timed endpoint such as H(t), an arrow chain of literal node names, a bidirected edge (`X ↔ Y`, `X <--> Y`, `bidirected(X, Y)`, or string-form `X <-> Y`), or a query role.",
    ))
end

function _authored_dag(labels, arrows, query_roles, graph_kind, estimand::Symbol = :total)
    state = DAGState(; graph_kind)
    for label in labels
        apply_command!(state, AddNode(NodeID(label), label))
    end
    for arrow in arrows
        if arrow.bidirected
            apply_command!(
                state,
                AddEdge(NodeID(arrow.src), NodeID(arrow.dst); edge_type=Bidirected),
            )
        else
            apply_command!(state, AddEdge(NodeID(arrow.src), NodeID(arrow.dst); lag=arrow.lag))
        end
    end
    roles = map(names -> NodeID[NodeID(name) for name in names], query_roles)
    apply_command!(state, SetQuery(DAGQuery(; roles..., estimand)))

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
            time_index=:optional,
        ),
    )
end
