# SPDX-License-Identifier: MIT

# DAGitty's DOT-style DAG syntax (Textor et al., https://dagitty.net/manual-3.x.pdf).
# Match unknown characters as tokens so malformed input cannot be skipped.
const _DAGITTY_TOKEN = r"\s+|//[^\r\n]*|\#[^\r\n]*|/\*.*?\*/|\"(?:[^\"\\]|\\.)*\"|<->|->|<-|[{}\[\]=;,]|[+-]?[0-9]+(?:\.[0-9]+)?(?![\p{L}\p{N}_])|[\p{L}\p{N}_.]+|\S"s
const _DAGITTY_ARROWS = ("->", "<-", "<->")
const _DAGITTY_ROLES = ("exposure", "outcome", "adjusted", "latent")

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

function _dagitty_name!(parser)
    token = _dagitty_take!(parser)
    if startswith(token, '"') && endswith(token, '"') && length(token) >= 2
        return replace(chop(token; head=1, tail=1), r"\\([\\\\\"])" => s"\1")
    end
    occursin(r"^(?:[\p{L}\p{N}_.]+|[+-][0-9]+(?:\.[0-9]+)?)$", token) ||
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

function _dagitty_endpoint!(parser; node_attributes=true)
    if _dagitty_peek(parser) == "{"
        _dagitty_take!(parser)
        return _dagitty_body!(parser)
    end
    name = _dagitty_name!(parser)
    attrs = get!(parser.attributes, name) do
        push!(parser.order, name)
        Dict{String,String}()
    end
    node_attributes && merge!(attrs, _dagitty_attrs!(parser))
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
        source = _dagitty_endpoint!(parser)
        append!(members, source)
        while _dagitty_peek(parser) in _DAGITTY_ARROWS
            arrow = _dagitty_take!(parser)
            target = _dagitty_endpoint!(parser; node_attributes=false)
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
quoted names, positions and the exposure, outcome, adjusted and latent roles.
Unpositioned nodes receive distinct positions along the horizontal axis.
Graph bounding boxes and other presentation attributes are ignored.
The `label` and `dagmakie_type` attributes preserve DAGMakie labels and visual types.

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
    return "\"" * replace(text, '\\' => "\\\\", '"' => "\\\"") * "\""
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
    to_dagitty(state) -> String

Export a static DAG with node identifiers, labels, positions, query roles and
directed or bidirected edges. Opaque metadata and display intervention previews
remain in the Julia state. Lagged or other unsupported edge kinds raise
`ArgumentError`.

```julia
to_dagitty(from_dagitty("dag { X -> Y }"))
```
"""
function to_dagitty(state::DAGState)
    state.semantics.graph_kind == :dag ||
        throw(ArgumentError("DAGitty DAG export requires graph_kind=:dag"))
    io = IOBuffer()
    println(io, "dag {")
    roles = zip(_DAGITTY_ROLES, (state.query.exposure, state.query.outcome,
                               state.query.conditioning, state.query.latent))
    for id in state.semantics.order
        node = state.semantics.nodes[id]
        attrs = String[name for (name, ids) in roles if id in ids]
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
    return String(take!(io))
end
