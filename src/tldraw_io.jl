# SPDX-License-Identifier: MIT

# Native tldraw page, geo, arrow and arrow-binding records.
# https://tldraw.dev/reference/tlschema/TLGeoShapeProps
# https://tldraw.dev/reference/tlschema/TLArrowShapeProps
# https://tldraw.dev/reference/tlschema/TLArrowBindingProps
const _TLDRAW_META = "dagmakie"
const _TLDRAW_VERSION = 1
const _TLDRAW_SCALE = 128.0

_tldraw_error(message) = throw(ArgumentError("tldraw: " * message))
_tldraw_vec(x, y) = Dict("x" => x, "y" => y)
_tldraw_tag(kind; fields...) = Dict(_TLDRAW_META => Dict{String,Any}(
    "version" => _TLDRAW_VERSION, "kind" => kind,
    (String(key) => value for (key, value) in fields)...,
))

function _tldraw_rich_text(label)
    paragraphs = [Dict{String,Any}("type" => "paragraph", "content" =>
        (isempty(line) ? [] : [Dict("type" => "text", "text" => line)]))
        for line in split(label, '\n')]
    return Dict("type" => "doc", "content" => paragraphs)
end

# Use the integer portion of a fractional index, increasing its length on carry.
function _tldraw_index(index)
    digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    length = ndigits(index; base=62)
    suffix = join(digits[div(index, 62^power) % 62 + 1] for power in length-1:-1:0)
    return string('a' + length - 1, suffix)
end

function _tldraw_shape(id, page_id, type, index, x, y, props, meta)
    return Dict{String,Any}(
        "id" => id, "typeName" => "shape", "type" => type, "parentId" => page_id,
        "index" => _tldraw_index(index), "x" => x, "y" => y, "rotation" => 0,
        "isLocked" => false, "opacity" => 1, "props" => props, "meta" => meta,
    )
end

function _tldraw_binding(id, arrow_id, target_id, terminal, anchor)
    return Dict{String,Any}(
        "id" => id, "typeName" => "binding", "type" => "arrow",
        "fromId" => arrow_id, "toId" => target_id, "meta" => Dict{String,Any}(),
        "props" => Dict{String,Any}(
            "terminal" => terminal, "normalizedAnchor" => _tldraw_vec(anchor, 0.5),
            "isExact" => false, "isPrecise" => anchor != 0.5, "snap" => "none",
        ),
    )
end

function _tldraw_decode_metadata(raw)
    literal = _tldraw_string(raw, "metadata literal")
    result = try
        _read_julia_literal(Meta.parse(literal))
    catch error
        error isa Union{ArgumentError,Base.Meta.ParseError,MethodError,TypeError,InexactError,OverflowError} || rethrow()
        _tldraw_error("invalid or unsupported DAGMakie metadata literal")
    end
    result isa Dict{Symbol,Any} || _tldraw_error("metadata must be a symbol-keyed dictionary")
    return result
end

const _TLDRAW_SCALAR_LITERALS = Union{
    Nothing, Missing, Bool, String, Symbol,
    Int8, Int16, Int32, Int64, Int128,
    UInt8, UInt16, UInt32, UInt64, UInt128,
    Float16, Float32, Float64,
}

_supports_julia_literal(::Any) = false
_supports_julia_literal(::_TLDRAW_SCALAR_LITERALS) = true
_supports_julia_literal(x::Tuple) = all(_supports_julia_literal, x)
_supports_julia_literal(x::Dict{Symbol, Any}) = all(_supports_julia_literal, values(x))
function _supports_julia_literal(x::Vector)
    isempty(x) && return eltype(x) === Any
    all(_supports_julia_literal, x) || return false
    return mapreduce(typeof, promote_type, x) === eltype(x)
end

function _tldraw_encode_metadata(metadata)
    _supports_julia_literal(metadata) ||
        _tldraw_error("metadata cannot be preserved by the DAGMakie literal format")
    return _julia_literal(metadata)
end

_tldraw_lag_label(lag) = lag === nothing ? "" : "lag $lag"

function _tldraw_node_record(state::DAGState, namespace::String, page_id::AbstractString, index::Int, id::NodeID)
    node = state.semantics.nodes[id]
    is_latent = node.node_type === Latent || id in state.query.latent
    x, y = state.layout[id] .* (_TLDRAW_SCALE, -_TLDRAW_SCALE)
    _validate_position((x, y))
    props = Dict{String,Any}(
        "geo" => get(node.metadata, :value_representation, nothing) === :interval_summary ? "rectangle" : "ellipse",
        "w" => 104, "h" => 60, "growY" => 0, "url" => "", "scale" => 1,
        "align" => "middle", "verticalAlign" => "middle", "font" => "sans",
        "color" => "black", "labelColor" => "black", "fill" => "solid",
        "dash" => is_latent ? "dashed" : "solid", "size" => "s",
        "flipX" => false, "flipY" => false, "richText" => _tldraw_rich_text(node.label),
    )
    meta = _tldraw_tag("node"; node_id=id.value, node_type=string(node.node_type),
        order=index, metadata=_tldraw_encode_metadata(node.metadata))
    shape_id = "shape:dagmakie-" * namespace * "-n-" * bytes2hex(codeunits(id.value))
    return _tldraw_shape(shape_id, page_id, "geo", length(state.semantics.edges) + index, x, y, props, meta)
end

function _tldraw_edge_records(edge::DAGEdgeState, nodes, namespace::String, page_id::AbstractString, index::Int, pairs)
    edge.edge_type in (Directed, Bidirected) || _tldraw_error("unsupported editable edge type")
    source, target = nodes[edge.src], nodes[edge.dst]
    x, y = source["x"], source["y"]
    self_edge = edge.src == edge.dst
    pair = minmax(edge.src.value, edge.dst.value)
    lane = get(pairs, pair, 0)
    pairs[pair] = lane + 1
    start_anchor, end_anchor = self_edge ? (0.25, 0.75) : (0.5, 0.5)
    dx, dy = (target["x"] - x, target["y"] - y)
    _validate_position((dx, dy))
    props = Dict{String,Any}(
        "kind" => "arc", "elbowMidPoint" => 0.5, "dash" => "solid", "size" => "s",
        "fill" => "none", "color" => "black", "labelColor" => "black",
        "bend" => self_edge ? 70 + 22lane : 22lane,
        "start" => _tldraw_vec(104start_anchor, 30), "end" => _tldraw_vec(dx + 104end_anchor, dy + 30),
        "arrowheadStart" => edge.edge_type === Bidirected ? "arrow" : "none",
        "arrowheadEnd" => "arrow", "labelPosition" => 0.5, "font" => "sans", "scale" => 1,
        "richText" => _tldraw_rich_text(_tldraw_lag_label(edge.lag)),
    )
    edge_id = "dagmakie-" * namespace * "-e-" * string(index)
    arrow_id = "shape:" * edge_id
    meta = _tldraw_tag("edge"; edge_type=string(edge.edge_type), order=index,
        lag=edge.lag === nothing ? nothing : string(edge.lag),
        metadata=_tldraw_encode_metadata(edge.metadata))
    return (
        _tldraw_shape(arrow_id, page_id, "arrow", index, x, y, props, meta),
        _tldraw_binding("binding:" * edge_id * "-start", arrow_id, source["id"], "start", start_anchor),
        _tldraw_binding("binding:" * edge_id * "-end", arrow_id, target["id"], "end", end_anchor),
    )
end

"""
    to_tldraw(state; page_id="page:dagmakie") -> Vector{Dict{String,Any}}

Export one page as JSON-ready native tldraw records. Insert these records into
a compatible editor store using `editor.store.put(records)` with an unused page
ID, then select the page. Node positions are the origins of the editable geo
shapes. One DAGMakie unit is 128 tldraw pixels and the vertical axis is reversed.

Version 1 stores graph kind, query, stable node IDs, display types, edge kinds,
lags and opaque metadata under `meta.dagmakie`. Metadata supports Julia
literal values that round-trip with their types through [`to_julia_code`](@ref)
and [`from_julia_code`](@ref), including symbolic temporal declarations.
Unsupported metadata raises `ArgumentError`.

The rich-text geo and arrow shapes and the separate arrow bindings conform
to the tldraw 5.7.0 record schema. The editor supplies its store schema and
session.
"""
function to_tldraw(state::DAGState; page_id::AbstractString="page:dagmakie")
    startswith(page_id, "page:") && length(page_id) > 5 ||
        _tldraw_error("expected a non-empty page: record ID")
    graph_query = Dict(string(role) => [id.value for id in getproperty(state.query, role)]
        for role in _DAG_QUERY_ROLES)
    query = Dict{String,Any}(graph_query..., "estimand" => string(state.query.estimand))
    page_meta = _tldraw_tag("graph"; graph_kind=string(state.semantics.graph_kind), query)
    records = [Dict{String,Any}(
        "id" => page_id, "typeName" => "page", "index" => "a1",
        "name" => "DAGMakie", "meta" => page_meta,
    )]

    namespace = bytes2hex(codeunits(page_id))
    nodes = Dict{NodeID,Dict{String,Any}}()
    for (index, id) in enumerate(state.semantics.order)
        shape = _tldraw_node_record(state, namespace, page_id, index, id)
        nodes[id] = shape
        push!(records, shape)
    end

    pairs = Dict{Tuple{String,String},Int}()
    for (index, edge) in enumerate(state.semantics.edges)
        push!(records, _tldraw_edge_records(edge, nodes, namespace, page_id, index, pairs)...)
    end
    return records
end

_tldraw_object(value, name) =
    value isa AbstractDict ? value : _tldraw_error("expected an object for $name")
_tldraw_array(value, name) =
    value isa AbstractVector ? value : _tldraw_error("expected an array for $name")
_tldraw_string(value, name) =
    value isa AbstractString ? String(value) : _tldraw_error("expected a string for $name")
_tldraw_field(record, key) = get(record, key) do
    _tldraw_error("required field $(repr(key)) is missing")
end

function _tldraw_number(value, name)
    value isa Real && !(value isa Bool) && isfinite(Float64(value)) ||
        _tldraw_error("expected a finite number for $name")
    return Float64(value)
end

function _tldraw_order(meta)
    order = _tldraw_field(meta, "order")
    order isa Integer && !(order isa Bool) && 0 < order <= typemax(Int) ||
        _tldraw_error("invalid order for a graph shape")
    return Int(order)
end

function _tldraw_plain_text(raw)
    document = _tldraw_object(raw, "rich text")
    _tldraw_field(document, "type") == "doc" || _tldraw_error("expected a rich-text document")
    paragraphs = _tldraw_array(get(document, "content", []), "rich-text content")
    return join(map(paragraphs) do raw_paragraph
        paragraph = _tldraw_object(raw_paragraph, "rich-text paragraph")
        _tldraw_field(paragraph, "type") == "paragraph" ||
            _tldraw_error("DAGMakie labels support rich-text paragraphs")
        runs = _tldraw_array(get(paragraph, "content", []), "rich-text paragraph content")
        join(map(runs) do raw_run
            run = _tldraw_object(raw_run, "rich-text run")
            type = _tldraw_field(run, "type")
            type == "hardBreak" && return "\n"
            type == "text" || _tldraw_error("DAGMakie labels support text and line breaks")
            return _tldraw_string(_tldraw_field(run, "text"), "label text")
        end)
    end, "\n")
end

function _tldraw_records(data::AbstractDict)
    haskey(data, "document") && return _tldraw_records(_tldraw_object(data["document"], "editor document"))
    haskey(data, "records") && return _tldraw_array(data["records"], "records")
    store = _tldraw_object(get(data, "store", data), "record store")
    for (key, raw) in pairs(store)
        record = _tldraw_object(raw, "store record")
        _tldraw_field(record, "id") == key || _tldraw_error("store key does not match record ID")
    end
    return values(store)
end

_tldraw_records(data::AbstractVector) = data

function _tldraw_tagged(record)
    meta = _tldraw_object(get(record, "meta", Dict()), "record metadata")
    return haskey(meta, _TLDRAW_META)
end

function _tldraw_read_tag(record, kind)
    tag = _tldraw_object(record["meta"][_TLDRAW_META], "DAGMakie metadata")
    version = _tldraw_field(tag, "version")
    version isa Integer && !(version isa Bool) && version == _TLDRAW_VERSION ||
        _tldraw_error("unsupported DAGMakie metadata version $(repr(version))")
    _tldraw_field(tag, "kind") == kind ||
        _tldraw_error("expected a DAGMakie $kind tag on $(record["id"])")
    return tag
end

function _tldraw_page_of(shape, records)
    parent_id = _tldraw_string(_tldraw_field(shape, "parentId"), "shape parent ID")
    seen = Set{String}()
    while !startswith(parent_id, "page:")
        parent_id in seen && _tldraw_error("shape parent loop at $parent_id")
        push!(seen, parent_id)
        haskey(records, parent_id) || _tldraw_error("unknown parent shape $parent_id")
        parent = records[parent_id]
        _tldraw_field(parent, "typeName") == "shape" ||
            _tldraw_error("expected a parent shape at $parent_id")
        parent_id = _tldraw_string(_tldraw_field(parent, "parentId"), "shape parent ID")
    end
    return parent_id
end

function _tldraw_query(raw)
    query = _tldraw_object(raw, "graph query")
    roles = map(_DAG_QUERY_ROLES) do role
        ids = _tldraw_array(_tldraw_field(query, string(role)), "query role $role")
        return NodeID[NodeID(_tldraw_string(id, "query node ID")) for id in ids]
    end
    estimand = _tldraw_string(_tldraw_field(query, "estimand"), "query estimand")
    return DAGQuery(roles..., Symbol(estimand))
end

function _tldraw_node(state, shape, tag)
    shape_id = shape["id"]
    startswith(shape_id, "shape:") || _tldraw_error("invalid geo shape ID $shape_id")
    type_name = _tldraw_string(_tldraw_field(tag, "node_type"), "node type")
    node_type = _parse_enum(NodeType, type_name)
    node_type === nothing && _tldraw_error("unknown node type $(repr(type_name))")
    id = NodeID(_tldraw_string(_tldraw_field(tag, "node_id"), "stable node ID"))
    props = _tldraw_object(_tldraw_field(shape, "props"), "geo shape properties")
    label = _tldraw_plain_text(_tldraw_field(props, "richText"))
    x, y = (_tldraw_number(_tldraw_field(shape, key), "node $key") for key in ("x", "y"))
    metadata = _tldraw_decode_metadata(_tldraw_field(tag, "metadata"))
    apply_command!(state, AddNode(id, label; node_type,
        position=(x / _TLDRAW_SCALE, y / -_TLDRAW_SCALE), metadata))
    return id
end

function _tldraw_lag(raw)
    raw === nothing && return nothing
    lag = tryparse(Int, _tldraw_string(raw, "edge lag"))
    lag === nothing && _tldraw_error("invalid edge lag $(repr(raw))")
    return lag
end

function _tldraw_edge(state, shape, tag, ends)
    arrow_id = shape["id"]
    startswith(arrow_id, "shape:") || _tldraw_error("invalid arrow shape ID $arrow_id")
    src, dst = get(ends, "start", nothing), get(ends, "end", nothing)
    src !== nothing && dst !== nothing || _tldraw_error("arrow $arrow_id must bind both terminals")
    edge_type_name = _tldraw_string(_tldraw_field(tag, "edge_type"), "edge type")
    edge_type = _parse_enum(EdgeType, edge_type_name)
    edge_type in (Directed, Bidirected) ||
        _tldraw_error("unsupported edge type $(repr(edge_type_name))")
    props = _tldraw_object(_tldraw_field(shape, "props"), "arrow properties")
    expected_start = edge_type === Bidirected ? "arrow" : "none"
    _tldraw_field(props, "arrowheadStart") == expected_start &&
        _tldraw_field(props, "arrowheadEnd") == "arrow" ||
        _tldraw_error("arrowheads on $arrow_id disagree with its declared edge type")
    lag = _tldraw_lag(_tldraw_field(tag, "lag"))
    _tldraw_plain_text(_tldraw_field(props, "richText")) == _tldraw_lag_label(lag) ||
        _tldraw_error("label on $arrow_id disagrees with its declared lag")
    metadata = _tldraw_decode_metadata(_tldraw_field(tag, "metadata"))
    apply_command!(state, AddEdge(src, dst; edge_type, lag, metadata))
    return nothing
end

function _tldraw_index_records(data)
    records = Dict{String,AbstractDict}()
    graph_pages = String[]
    for raw in _tldraw_records(data)
        record = _tldraw_object(raw, "record")
        id = _tldraw_string(_tldraw_field(record, "id"), "record ID")
        haskey(records, id) && _tldraw_error("duplicate record ID $id")
        records[id] = record
        if _tldraw_field(record, "typeName") == "page" && _tldraw_tagged(record)
            push!(graph_pages, id)
        end
    end
    return (; records, graph_pages)
end

function _tldraw_resolve_page(graph_pages, page_id)
    if page_id === nothing
        isempty(graph_pages) && _tldraw_error("no tagged DAGMakie graph page found")
        length(graph_pages) == 1 || _tldraw_error("choose a tagged graph page with page_id")
        page_id = only(graph_pages)
    end
    resolved = _tldraw_string(page_id, "page ID")
    resolved in graph_pages && startswith(resolved, "page:") ||
        _tldraw_error("no tagged DAGMakie graph page at $(repr(resolved))")
    return resolved
end

function _tldraw_collect_shapes(records, graph_pages, page_id)
    nodes, arrows = Tuple{AbstractDict,AbstractDict}[], Tuple{AbstractDict,AbstractDict}[]
    arrow_ids = Set{String}()
    for (id, record) in pairs(records)
        _tldraw_tagged(record) || continue
        type_name = record["typeName"]
        type_name == "page" && continue
        type_name == "shape" || _tldraw_error("DAGMakie tag on unsupported record $id")
        owner = _tldraw_page_of(record, records)
        haskey(records, owner) && owner in graph_pages ||
            _tldraw_error("tagged shape $id must belong to a tagged DAGMakie page")
        owner == page_id || continue
        record["parentId"] == page_id || _tldraw_error("grouped graph shape $id is unsupported")
        iszero(_tldraw_number(_tldraw_field(record, "rotation"), "shape rotation")) ||
            _tldraw_error("rotated graph shape $id is unsupported")
        type = _tldraw_field(record, "type")
        if type == "geo"
            push!(nodes, (record, _tldraw_read_tag(record, "node")))
        elseif type == "arrow"
            push!(arrows, (record, _tldraw_read_tag(record, "edge")))
            push!(arrow_ids, id)
        else
            _tldraw_error("unsupported graph shape type $(repr(type)) on $id")
        end
    end
    return (; nodes, arrows, arrow_ids)
end

function _tldraw_collect_bindings(records, arrow_ids, ids, page_id)
    terminals = Dict{String,Dict{String,NodeID}}()
    for (id, record) in pairs(records)
        record["typeName"] == "binding" || continue
        arrow_id = get(record, "fromId", nothing)
        arrow_id in arrow_ids || continue
        _tldraw_field(record, "type") == "arrow" && startswith(id, "binding:") ||
            _tldraw_error("invalid arrow binding $id")
        target = _tldraw_string(_tldraw_field(record, "toId"), "binding target")
        haskey(ids, target) || _tldraw_error("binding $id must target a tagged node on $page_id")
        props = _tldraw_object(_tldraw_field(record, "props"), "arrow binding properties")
        terminal = _tldraw_string(_tldraw_field(props, "terminal"), "binding terminal")
        terminal in ("start", "end") || _tldraw_error("invalid terminal on binding $id")
        ends = get!(() -> Dict{String,NodeID}(), terminals, arrow_id)
        haskey(ends, terminal) && _tldraw_error("duplicate $terminal binding on $arrow_id")
        ends[terminal] = ids[target]
    end
    return terminals
end

"""
    from_tldraw(data; page_id=nothing) -> DAGState

Read version 1 DAGMakie records from a native tldraw record array, an ID-keyed
store, a store or editor snapshot, or a decoded `.tldr` document with a
`records` array. Select the sole tagged graph page, or provide its `page_id`
when several graphs are present. Untagged canvas shapes and annotation arrows
are ignored. Use `meta.dagmakie` to explicitly identify graph nodes and edges.

Geo rich text supplies plain labels and the shape origins give positions.
An edge follows its start and end bindings to tagged nodes on the selected
page. Graph kind, display types, query roles and temporal declarations are
read from DAGMakie metadata. Grouped or rotated graph shapes, malformed bindings,
duplicates and conflicting arrowheads or lag labels raise `ArgumentError`. The imported
state starts with empty undo and redo histories.
"""
function from_tldraw(data::Union{AbstractDict,AbstractVector}; page_id=nothing)
    records, graph_pages = _tldraw_index_records(data)
    resolved_page = _tldraw_resolve_page(graph_pages, page_id)
    config = _tldraw_read_tag(records[resolved_page], "graph")
    graph_kind = _tldraw_string(_tldraw_field(config, "graph_kind"), "graph kind")
    state = DAGState(; graph_kind=Symbol(graph_kind))

    shapes = _tldraw_collect_shapes(records, graph_pages, resolved_page)
    by_order(entry) = (_tldraw_order(last(entry)), first(entry)["id"])

    ids = Dict{String,NodeID}()
    for (shape, tag) in sort!(shapes.nodes; by=by_order)
        ids[shape["id"]] = _tldraw_node(state, shape, tag)
    end
    terminals = _tldraw_collect_bindings(records, shapes.arrow_ids, ids, resolved_page)
    for (shape, tag) in sort!(shapes.arrows; by=by_order)
        _tldraw_edge(state, shape, tag, get(terminals, shape["id"], Dict{String,NodeID}()))
    end
    apply_command!(state, SetQuery(_tldraw_query(_tldraw_field(config, "query"))))
    empty!(state.history.undo)
    return state
end
