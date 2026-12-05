# SPDX-License-Identifier: MIT

# DAGitty's DOT-style DAG syntax (Textor et al., https://dagitty.net/manual-3.x.pdf).
# Match unknown characters as tokens so malformed input cannot be skipped.
const _DAGITTY_TOKEN = r"\s+|//[^\r\n]*|\#[^\r\n]*|/\*.*?\*/|\"(?:\\(?:\"|[\r\n]+)|[^\"\x00-\x1f\x7f])*+\"|<->|->|<-|[{}\[\]=;,+]|-?[\p{L}\p{N}_.]+|\S"s
const _DAGITTY_ARROWS = ("->", "<-", "<->")
const _DAGITTY_ROLES = ("exposure", "outcome", "adjusted")

# DAGitty reserves graph and node, and its vertex lookup also sees Object.prototype.
const _DAGITTY_UNUSABLE_IDS = (
    "graph", "node", "constructor", "toString", "__proto__", "valueOf",
    "hasOwnProperty", "toLocaleString", "propertyIsEnumerable", "isPrototypeOf",
    "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__",
)

mutable struct _DagittyParser
    tokens::Vector{String}
    cursor::Int
    order::Vector{String}
    attributes::Dict{String,Dict{String,String}}
    edges::Vector{Tuple{String,String,EdgeType}}
end

_dagitty_peek(parser) = get(parser.tokens, parser.cursor, "")
function _dagitty_take!(parser)
    token = _dagitty_peek(parser)
    isempty(token) && throw(ArgumentError("Unexpected end of DAGitty input"))
    parser.cursor += 1
    return token
end

function _dagitty_expect!(parser, expected)
    token = _dagitty_take!(parser)
    token == expected || throw(ArgumentError("Expected $(repr(expected)), got $(repr(token))"))
end

_dagitty_isquoted(token) = startswith(token, '"') && length(token) >= 2

function _dagitty_string(token)
    _dagitty_isquoted(token) || throw(ArgumentError("Expected a quoted DAGitty string"))
    return replace(chop(token; head=1, tail=1), r"\\(?:\"|[\r\n]+)" =>
        (escape -> endswith(escape, '"') ? "\"" : ""))
end

function _dagitty_name!(parser)
    token = _dagitty_take!(parser)
    if _dagitty_isquoted(token)
        value = _dagitty_string(token)
        while _dagitty_peek(parser) == "+"
            _dagitty_take!(parser)
            value *= _dagitty_string(_dagitty_take!(parser))
        end
        return value
    end
    occursin(r"^-?[\p{L}\p{N}_.]+$", token) ||
        throw(ArgumentError("Expected a DAGitty name or value, got $(repr(token))"))
    return token
end

function _dagitty_attrs!(parser)
    attrs = Dict{String,String}()
    while _dagitty_peek(parser) == "["
        _dagitty_take!(parser)
        while _dagitty_peek(parser) != "]"
            if _dagitty_peek(parser) in (",", ";")
                _dagitty_take!(parser)
                continue
            end
            name = _dagitty_name!(parser)
            if _dagitty_peek(parser) == "="
                _dagitty_take!(parser)
                attrs[name] = _dagitty_name!(parser)
            else
                attrs[name] = ""
            end
        end
        _dagitty_expect!(parser, "]")
    end
    return attrs
end

function _dagitty_validate_id(name)
    name in _DAGITTY_UNUSABLE_IDS &&
        throw(ArgumentError("DAGitty cannot use $(repr(name)) as a node identifier"))
end

function _dagitty_endpoint!(parser)
    if _dagitty_peek(parser) == "{"
        _dagitty_take!(parser)
        return _dagitty_body!(parser)
    end
    name = _dagitty_name!(parser)
    _dagitty_validate_id(name)
    get!(parser.attributes, name) do
        push!(parser.order, name)
        Dict{String,String}()
    end
    return [name]
end

function _dagitty_body!(parser)
    members = String[]
    while _dagitty_peek(parser) != "}"
        if _dagitty_peek(parser) in (";", ",")
            _dagitty_take!(parser)
            continue
        end
        if _dagitty_peek(parser) == "bb" && get(parser.tokens, parser.cursor + 1, "") == "="
            _dagitty_expect!(parser, "bb")
            _dagitty_expect!(parser, "=")
            _dagitty_name!(parser)
            continue
        end
        if _dagitty_peek(parser) == "graph" && get(parser.tokens, parser.cursor + 1, "") == "["
            _dagitty_take!(parser)
            _dagitty_attrs!(parser)
            continue
        end
        grouped = _dagitty_peek(parser) == "{"
        source = _dagitty_endpoint!(parser)
        append!(members, source)
        if !(_dagitty_peek(parser) in _DAGITTY_ARROWS)
            grouped || merge!(parser.attributes[only(source)], _dagitty_attrs!(parser))
            continue
        end
        while _dagitty_peek(parser) in _DAGITTY_ARROWS
            arrow = _dagitty_take!(parser)
            target = _dagitty_endpoint!(parser)
            append!(members, target)
            for src in source, dst in target
                edge = if arrow == "<->"
                    isless(dst, src) ? (dst, src, Bidirected) : (src, dst, Bidirected)
                elseif arrow == "<-"
                    (dst, src, Directed)
                else
                    (src, dst, Directed)
                end
                push!(parser.edges, edge)
            end
            source = target
        end
        _dagitty_attrs!(parser) # Edge presentation attributes are not node attributes.
    end
    _dagitty_expect!(parser, "}")
    return unique!(members)
end

function _dagitty_position(attrs, index)
    haskey(attrs, "pos") || return (Float64(index - 1), 0.0)
    pieces = split(attrs["pos"], ',')
    length(pieces) == 2 || throw(ArgumentError("DAGitty position requires two coordinates"))
    coordinates = map(piece -> tryparse(Float64, strip(piece)), pieces)
    all(value -> value !== nothing && isfinite(value), coordinates) ||
        throw(ArgumentError("Invalid DAGitty position $(repr(attrs["pos"]))"))
    return (coordinates[1]::Float64, coordinates[2]::Float64)
end

# Query roles and explicitly assigned visual types are independent.
function _dagitty_node_type(attrs)
    if haskey(attrs, "dagmakie_type")
        for node_type in instances(NodeType)
            string(node_type) == attrs["dagmakie_type"] && return node_type
        end
        throw(ArgumentError("Unknown DAGMakie node type $(repr(attrs["dagmakie_type"]))"))
    end
    return Observed
end

"""
    from_dagitty(text) -> DAGState

Import a DAGitty `dag { … }` definition with directed and bidirected edges,
edge chains, brace groups, quoted names, positions and the exposure, outcome,
adjusted and latent roles. Selection nodes and other graph kinds raise
`ArgumentError`.
Unpositioned nodes receive distinct positions along the horizontal axis.
Graph bounding boxes, edge attributes and unrecognised node attributes are
ignored. `label` stores the display label independently of the identifier.
`dagmakie_type` is a DAGMakie extension for node display types.

See the [DAGitty manual](https://www.dagitty.net/manual-3.x.pdf) for the graph syntax.

```julia
state = from_dagitty("dag { X [exposure]; Y [outcome]; X -> Y }")
```
"""
function from_dagitty(text::AbstractString)
    tokens = String[m.match for m in eachmatch(_DAGITTY_TOKEN, text)
        if !isspace(first(m.match)) && !any(prefix -> startswith(m.match, prefix), ("//", "/*", "#"))]
    parser = _DagittyParser(tokens, 1, String[], Dict{String,Dict{String,String}}(),
                            Tuple{String,String,EdgeType}[])
    _dagitty_expect!(parser, "dag")
    _dagitty_peek(parser) != "{" && _dagitty_name!(parser) # Optional graph name.
    _dagitty_expect!(parser, "{")
    _dagitty_body!(parser)
    isempty(_dagitty_peek(parser)) || throw(ArgumentError("Trailing DAGitty input"))

    state = DAGState()
    aliases = (("l", "latent"), ("unobserved", "latent"), ("u", "latent"),
               ("source", "exposure"), ("e", "exposure"), ("target", "outcome"),
               ("o", "outcome"), ("a", "adjusted"), ("s", "selected"))
    for (index, name) in enumerate(parser.order)
        attrs = parser.attributes[name]
        for (alias, canonical) in aliases
            haskey(attrs, alias) && (attrs[canonical] = attrs[alias])
        end
        haskey(attrs, "selected") &&
            throw(ArgumentError("DAGitty selection nodes are unsupported"))
        apply_command!(state, AddNode(NodeID(name), get(attrs, "label", name);
                                      node_type=_dagitty_node_type(attrs),
                                      position=_dagitty_position(attrs, index)))
    end
    for (src, dst, edge_type) in unique(parser.edges)
        apply_command!(state, AddEdge(NodeID(src), NodeID(dst); edge_type))
    end
    role(name) = NodeID[NodeID(id) for id in parser.order if haskey(parser.attributes[id], name)]
    query = DAGQuery(; exposure=role("exposure"), outcome=role("outcome"),
                     conditioning=role("adjusted"), latent=role("latent"))
    apply_command!(state, SetQuery(query))
    empty!(state.history.undo)
    return state
end

function _dagitty_quote(text)
    isvalid(text) && !occursin(r"[\x00-\x1f\x7f]", text) ||
        throw(ArgumentError("DAGitty cannot encode control characters or invalid UTF-8 in a name or label"))
    quoted = replace(text, '"' => "\\\"")
    # A line continuation separates a final literal backslash from the closing quote.
    endswith(text, '\\') && (quoted *= "\\\n")
    return "\"" * quoted * "\""
end

# DAGitty's coordinate grammar accepts decimal notation only.
function _dagitty_coordinate(value)
    parts = split(string(value), 'e')
    length(parts) == 1 && return parts[1]
    mantissa, exponent = parts
    negative = startswith(mantissa, '-')
    magnitude = negative ? mantissa[2:end] : mantissa
    integer, fraction = split(magnitude, '.')
    digits = integer * fraction
    point = length(integer) + parse(Int, exponent)
    decimal = if point <= 0
        "0." * repeat("0", -point) * digits
    elseif point >= length(digits)
        digits * repeat("0", point - length(digits))
    else
        digits[1:point] * "." * digits[point+1:end]
    end
    return negative ? "-" * decimal : decimal
end

"""
    to_dagitty(state; strict=false) -> String

Export a static DAG with node identifiers, labels, positions, query roles and
directed or bidirected edges. Query roles are written as node attributes.
Node display types use the `dagmakie_type` extension. Nodes with the
`Latent` display type also receive the standard `latent` attribute,
matching their treatment in identification. Re-import adds those nodes to
the explicit latent query role. A zero lag is exported as an unlagged edge.

Node and edge metadata, display intervention previews and non-total estimands
are omitted with a warning, limited to one per combination of omissions by
loggers that honour message limits. Set `strict=true` to reject these omissions.
Other graph kinds, positive lags and unrepresentable names or labels raise
`ArgumentError` in either mode.

```julia
to_dagitty(from_dagitty("dag { X -> Y }"))
```
"""
function to_dagitty(state::DAGState; strict::Bool=false)
    state.semantics.graph_kind == :dag ||
        throw(ArgumentError("DAGitty DAG export requires graph_kind=:dag"))
    io = IOBuffer()
    println(io, "dag {")
    roles = zip(_DAGITTY_ROLES, (state.query.exposure, state.query.outcome, state.query.conditioning))
    for id in state.semantics.order
        node = state.semantics.nodes[id]
        _dagitty_validate_id(id.value)
        attrs = String[name for (name, ids) in roles if id in ids]
        (node.node_type === Latent || id in state.query.latent) && push!(attrs, "latent")
        node.node_type != Observed && push!(attrs, "dagmakie_type=" * string(node.node_type))
        node.label != id.value && push!(attrs, "label=" * _dagitty_quote(node.label))
        position = join(map(_dagitty_coordinate, state.layout[id]), ",")
        push!(attrs, "pos=" * _dagitty_quote(position))
        println(io, "  ", _dagitty_quote(id.value), " [", join(attrs, ", "), "]")
    end
    for edge in state.semantics.edges
        something(edge.lag, 0) == 0 && edge.edge_type in (Directed, Bidirected) ||
            throw(ArgumentError("DAGitty DAG export supports only unlagged directed and bidirected edges"))
        src, dst = edge.src.value, edge.dst.value
        bidirected = edge.edge_type == Bidirected
        bidirected && isless(dst, src) && ((src, dst) = (dst, src))
        arrow = bidirected ? " <-> " : " -> "
        println(io, "  ", _dagitty_quote(src), arrow, _dagitty_quote(dst))
    end
    println(io, "}")

    omitted = String[]
    any(node -> !isempty(node.metadata), values(state.semantics.nodes)) && push!(omitted, "node metadata")
    any(edge -> !isempty(edge.metadata), state.semantics.edges) && push!(omitted, "edge metadata")
    isempty(state.query.intervention_preview) || push!(omitted, "intervention preview")
    state.query.estimand === :total || push!(omitted, "estimand")
    if !isempty(omitted)
        message = "DAGitty cannot represent " * join(omitted, ", ")
        strict && throw(ArgumentError(message))
        @warn message _id=Symbol("dagitty_export_omissions_", join(omitted, "_")) maxlog=1
    end
    return String(take!(io))
end
