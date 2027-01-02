# SPDX-License-Identifier: MIT

const PROTOCOL_VERSION = 1

mutable struct StudioSession
    state::DAGState
    lock::ReentrantLock
    identified_revision::Int
    identification::Any
    code_revision::Int
    code_semantic_revision::Int
    dagitty_cache::Any
    julia_cache::Any
end

StudioSession(state) = StudioSession(deepcopy(state), ReentrantLock(), -1, nothing, -1, -1, nothing, nothing)

struct ImportGraph <: Command
    state::DAGState
end

function DAGMakie._apply!(snapshot::DAGMakie.DAGSnapshot, cmd::ImportGraph)
    snapshot.semantics = cmd.state.semantics
    snapshot.layout = cmd.state.layout
    snapshot.query = cmd.state.query
    return DAGMakie.DAGChange(true, true, true)
end

function studio_code(writer, state)
    try
        return (; text=writer(state), error=nothing)
    catch err
        err isa ArgumentError || rethrow()
        return (; text="", error=sprint(showerror, err))
    end
end

function wire_identification(result)
    ids(nodes) = [id.value for id in nodes]
    edge_ids(edges) = [(src.value, dst.value, string(kind)) for (src,dst,kind) in edges]
    return (; result.status, result.strategy, result.diagnostics,
            paths=(;
                open=edge_ids(result.open_edges),
                causal=edge_ids(result.causal_edges),
                biasing=edge_ids(result.biasing_edges),
                blocked=edge_ids(result.blocked_edges),
            ),
            adjustment_sets=map(ids,result.adjustment_sets),
            mediators=ids(result.mediators), instruments=ids(result.instruments))
end

function studio_snapshot(studio)
    state = studio.state
    semantics = state.semantics
    if studio.identified_revision != state.semantic_revision
        studio.identification = DAGMakie.evaluate_query(state)
        studio.identified_revision = state.semantic_revision
    end
    if studio.code_revision != state.revision || studio.code_semantic_revision != state.semantic_revision
        studio.dagitty_cache = studio_code(to_dagitty, state)
        # Prefer readable `@dag` + MoveNode layout for the Graph code panel;
        # fall back to the full command script when edge metadata, specialised node types, etc. need it.
        studio.julia_cache = studio_code(state) do s
            try
                to_julia_code(s; target=:dag)
            catch err
                err isa ArgumentError || rethrow()
                to_julia_code(s; target=:dagmakie)
            end
        end
        studio.code_revision = state.revision
        studio.code_semantic_revision = state.semantic_revision
    end
    return (;
        revision=state.revision, semantic_revision=state.semantic_revision,
        nodes=[(; id=id.value, label=semantics.nodes[id].label,
                 position=state.layout[id],
                 metadata=Dict(string(k) => string(v) for (k, v) in semantics.nodes[id].metadata))
               for id in semantics.order],
        edges=[(; src=e.src.value, dst=e.dst.value, type=string(e.edge_type), lag=e.lag)
               for e in semantics.edges],
        query=merge(
            Dict{Symbol, Any}(role => [id.value for id in getproperty(state.query, role)] for role in DAGMakie._DAG_QUERY_ROLES),
            Dict{Symbol, Any}(:estimand => string(state.query.estimand)),
        ),
        undo=!isempty(state.history.undo), redo=!isempty(state.history.redo),
        identification=wire_identification(studio.identification),
        dagitty=studio.dagitty_cache,
        julia=studio.julia_cache,
    )
end

function json_field(message, key, type)
    value = get(message, key, nothing)
    value isa type || throw(ArgumentError("Invalid studio field \"$key\"."))
    return value
end

wire_id(message, key) = NodeID(json_field(message, key, AbstractString))

function wire_position(message)
    position = json_field(message, "position", AbstractVector)
    length(position) == 2 && all(x -> x isa Real && !(x isa Bool), position) ||
        throw(ArgumentError("Expected two numeric coordinates."))
    return (Float64(position[1]), Float64(position[2]))
end

function wire_edge_type(message)
    kind = get(message, "type", "Directed")
    kind isa AbstractString || throw(ArgumentError("Unknown edge type."))
    edge_type = DAGMakie._parse_enum(EdgeType, kind)
    edge_type in (Directed, Bidirected) && return edge_type
    throw(ArgumentError("Unknown edge type."))
end

function toggle_role(state, message)
    roles_list = DAGMakie._DAG_QUERY_ROLES
    role = findfirst(==(json_field(message, "role", AbstractString)), string.(roles_list))
    role === nothing && throw(ArgumentError("Unknown query role."))
    id = wire_id(message, "id")
    roles = map(roles_list) do key
        ids = getproperty(state.query, key)
        key != roles_list[role] && return ids
        return id in ids ? filter(!=(id), ids) : [ids; id]
    end
    return SetQuery(DAGQuery(roles..., state.query.estimand))
end

function set_estimand(state, message)
    raw = json_field(message, "estimand", AbstractString)
    estimand = raw == "total" ? :total : raw == "direct" ? :direct : raw == "indirect" ? :indirect :
        throw(ArgumentError("Unknown estimand \"$raw\"."))
    roles = map(key -> getproperty(state.query, key), DAGMakie._DAG_QUERY_ROLES)
    return SetQuery(DAGQuery(roles..., estimand))
end

function read_command(state, op, msg)
    if op == "add_node"
        return AddNode(wire_id(msg, "id"), json_field(msg, "label", AbstractString);
                       position=wire_position(msg))
    elseif op == "move_node"
        return MoveNode(wire_id(msg, "id"), wire_position(msg))
    elseif op == "rename_node"
        return RenameNode(wire_id(msg, "id"), json_field(msg, "label", String))
    elseif op == "set_node_metadata"
        raw_meta = json_field(msg, "metadata", AbstractDict)
        return SetNodeMetadata(wire_id(msg, "id"), raw_meta)
    elseif op == "remove_node"
        return RemoveNode(wire_id(msg, "id"))
    elseif op == "add_edge" || op == "preview_edge"
        lag = get(msg, "lag", nothing)
        lag isa Union{Int,Nothing} || throw(ArgumentError("Invalid edge lag."))
        return AddEdge(wire_id(msg, "src"), wire_id(msg, "dst"); edge_type=wire_edge_type(msg), lag)
    elseif op == "remove_edge"
        lag = get(msg, "lag", nothing)
        lag isa Union{Int,Nothing} || throw(ArgumentError("Invalid edge lag."))
        return RemoveEdge(wire_id(msg, "src"), wire_id(msg, "dst");
                          edge_type=wire_edge_type(msg), lag)
    elseif op == "toggle_role"
        return toggle_role(state, msg)
    elseif op == "set_estimand"
        return set_estimand(state, msg)
    elseif op == "import_dagitty"
        return ImportGraph(from_dagitty(json_field(msg, "code", AbstractString)))
    elseif op == "import_julia"
        return ImportGraph(DAGMakie.from_julia_code(json_field(msg, "code", AbstractString)))
    elseif op == "undo"
        return Undo()
    elseif op == "redo"
        return Redo()
    end
    throw(ArgumentError("Unknown studio command."))
end

function studio_request(studio::StudioSession, raw::AbstractString)
    lock(studio.lock) do
        state = studio.state
        request = nothing
        op = nothing
        try
            ncodeunits(raw) <= 1_000_000 || throw(ArgumentError("Studio command exceeds 1 MB."))
            message = Bonito.JSON.parse(raw)
            message isa AbstractDict || throw(ArgumentError("Expected a studio command object."))
            request = json_field(message, "request", Int)
            json_field(message, "version", Int) == PROTOCOL_VERSION ||
                throw(ArgumentError("Unsupported studio protocol version."))
            op = json_field(message, "op", String)
            revision = json_field(message, "revision", Int)
            revision == state.revision || throw(ArgumentError("The graph has changed. Retry the command."))
            if op == "preview_edge"
                command = read_command(state, op, message)
                preview = DAGMakie.preview_command(state, command)
                return (; request, preview=wire_identification(preview.result))
            elseif op == "export_svg" || op == "export_pdf"
                format = op == "export_svg" ? :svg : :pdf
                bytes = DAGMakie._studio_export(Val(:cairo), state, format)
                return (; request, download=(; format, data=Bonito.base64encode(bytes)))
            end
            command = read_command(state, op, message)
            diff = apply_command!(state, command; expected_revision=revision)
            return (; request, imported=command isa ImportGraph, snapshot=studio_snapshot(studio),
                    diff=(; semantics=diff.semantics_changed,
                           query=diff.query_changed, layout=diff.layout_changed))
        catch err
            if !(err isa ArgumentError)
                @error "DAG studio command failed" exception=(err, catch_backtrace())
            end
            reason = err isa ArgumentError ? sprint(showerror, err) : "The studio could not process this command."
            return (; request, error=reason,
                    snapshot=op == "preview_edge" ? nothing : studio_snapshot(studio))
        end
    end
end
