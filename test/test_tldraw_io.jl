@testset "Editable tldraw records" begin
    exposure, outcome, confounder = NodeID.(("A/α", "Y", "U"))
    state = DAGState(; graph_kind=:digraph)
    apply_command!(state, AddNode(exposure, "Exposure\nα"; node_type=Treatment,
        position=(-1.25, 2.5), metadata=Dict(
            :temporal_support => :from_onset, :onset_time => 2,
            :value_representation => :interval_summary, :referent_id => :cohort,
            :details => (missing, :α, typemax(UInt128), Float16(-Inf)),
        )))
    apply_command!(state, AddNode(outcome, "Outcome"; position=(3.125, 0.5)))
    apply_command!(state, AddNode(confounder, "Confounder";
        position=(0.0, 3.0)))
    apply_command!(state, AddEdge(exposure, outcome; lag=2,
        metadata=Dict(:relation_kind => :causal_influence)))
    apply_command!(state, AddEdge(outcome, exposure; edge_type=Bidirected))
    apply_command!(state, AddEdge(outcome, outcome; lag=1))
    apply_command!(state, SetQuery(DAGQuery(; exposure=[exposure], outcome=[outcome],
        latent=[confounder], conditioning=[confounder, outcome],
        intervention_preview=[exposure], estimand=:direct)))

    records = to_tldraw(state)
    node_a, node_y, node_u = records[2:4]
    first_arrow, first_start, first_end = records[5:7]
    @test count(r -> r["typeName"] == "binding", records) == 6
    @test node_a["y"] == -320.0
    @test node_a["props"]["geo"] == "rectangle"
    @test node_u["props"]["dash"] == "dashed"
    @test records[8]["props"]["arrowheadStart"] == "arrow"
    @test first_start["toId"] == node_a["id"]
    @test first_end["toId"] == node_y["id"]

    decoded = from_tldraw(reverse(records))
    @test to_julia_code(decoded) == to_julia_code(state)
    @test decoded.layout == state.layout
    @test node_state(decoded, confounder).node_type === Observed
    @test isempty(decoded.history.undo)
    @test isempty(decoded.history.redo)
    @test decoded.semantics.nodes[exposure].metadata[:details] ===
        state.semantics.nodes[exposure].metadata[:details]
    @test to_tldraw(decoded) == records
    store = Dict(r["id"] => r for r in records)
    @test to_tldraw(from_tldraw(Dict("document" => Dict("store" => store)))) == records
    @test to_tldraw(from_tldraw(Dict("records" => records))) == records

    additional = to_tldraw(DAGState(); page_id="page:empty")
    @test_throws ArgumentError from_tldraw(vcat(additional, records))
    @test isempty(from_tldraw(vcat(additional, records); page_id="page:empty").semantics.order)
    @test to_tldraw(from_tldraw(vcat(additional, records); page_id=records[1]["id"])) == records
    @test_throws ArgumentError to_tldraw(state; page_id="invalid")

    edited = deepcopy(records)
    edited[2]["x"] += 64
    edited[2]["y"] -= 128
    edited[2]["props"]["richText"] = Dict("type" => "doc", "content" => [
        Dict("type" => "paragraph", "content" => [
            Dict("type" => "text", "text" => "New ", "marks" => [Dict("type" => "bold")]),
            Dict("type" => "text", "text" => "exposure"),
            Dict("type" => "hardBreak"),
            Dict("type" => "text", "text" => "α"),
        ]),
    ])
    edited[7]["toId"] = node_u["id"]
    note = Dict("id" => "shape:note", "typeName" => "shape", "type" => "note",
        "parentId" => records[1]["id"])
    annotation = merge(first_arrow, Dict("id" => "shape:annotation", "meta" => Dict()))
    annotation_binding = merge(first_start, Dict("id" => "binding:annotation",
        "fromId" => annotation["id"], "toId" => note["id"]))
    append!(edited, [note, annotation, annotation_binding])
    edited_state = from_tldraw(edited)
    @test node_state(edited_state, exposure).label == "New exposure\nα"
    @test edited_state.layout[exposure] == (-0.75, 3.5)
    @test edited_state.semantics.order == state.semantics.order
    @test edited_state.semantics.edges[1].dst == confounder
    @test length(edited_state.semantics.edges) == 3

    @test_throws ArgumentError from_tldraw([note, annotation, annotation_binding])
    @test_throws ArgumentError from_tldraw(vcat(records, [first_start]))
    @test_throws ArgumentError from_tldraw(vcat(records[1:5], records[7:end]))
    @test_throws ArgumentError from_tldraw(vcat(records, [
        merge(first_start, Dict("id" => "binding:duplicate-terminal")),
    ]))
    @test_throws ArgumentError from_tldraw(vcat(records, [
        merge(node_a, Dict("id" => "shape:duplicate-stable-node")),
    ]))
    malformed = deepcopy(records)
    malformed[6]["toId"] = note["id"]
    @test_throws ArgumentError from_tldraw(vcat(malformed, [note]))
    malformed = deepcopy(records)
    malformed[5]["meta"]["dagmakie"]["edge_type"] = "Undirected"
    @test_throws ArgumentError from_tldraw(malformed)
    malformed = deepcopy(records)
    malformed[5]["props"]["arrowheadStart"] = "arrow"
    @test_throws ArgumentError from_tldraw(malformed)
    malformed = deepcopy(records)
    malformed[5]["props"]["richText"]["content"][1]["content"][1]["text"] = "lag 7"
    @test_throws ArgumentError from_tldraw(malformed)
    malformed = deepcopy(records)
    malformed[2]["rotation"] = 0.5
    @test_throws ArgumentError from_tldraw(malformed)
    malformed = deepcopy(records)
    group = Dict("id" => "shape:group", "typeName" => "shape", "type" => "group",
        "parentId" => records[1]["id"])
    malformed[2]["parentId"] = group["id"]
    @test_throws ArgumentError from_tldraw(vcat(malformed, [group]))
    malformed = deepcopy(records)
    malformed[2]["meta"]["dagmakie"]["metadata"] = "error(\"external code\")"
    @test_throws ArgumentError from_tldraw(malformed)
    malformed = deepcopy(records)
    malformed[1]["meta"]["dagmakie"]["version"] = 2
    @test_throws ArgumentError from_tldraw(malformed)

    many = DAGState()
    for index in 1:63
        apply_command!(many, AddNode(NodeID(index), "Node $index"))
    end
    indices = [record["index"] for record in to_tldraw(many)[2:end]]
    @test issorted(indices) && allunique(indices)

    for metadata in (Dict(:mixed => Any[Int8(1), Int16(2)]), Dict(:empty => Int[]))
        typed = DAGState()
        apply_command!(typed, AddNode(NodeID("typed"), "Typed"; metadata))
        @test_throws ArgumentError to_tldraw(typed)
    end
end
