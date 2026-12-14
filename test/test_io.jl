if Base.find_package("CausalDynamics") !== nothing
    import CausalDynamics
end

@testset "DAGitty syntax and Julia export" begin
    state = from_dagitty("""
        dag graph_name {
            bb="0,0,10,10"
            "A old" [exposure, label="A \\"new\\"", pos="-1.25,2.5"]
            Y [outcome, pos="1e-7,3"]
            U [latent]; Z [adjusted]
            "A old" -> {M Y}
            M->Y [pos="8,9"]
            "A old" <-> Y
            U -> "A old" <- Z -> Y
        }
        """)
    exposure = NodeID("A old")
    @test state.query.exposure == [exposure]
    @test state.query.outcome == [NodeID("Y")]
    @test state.query.conditioning == [NodeID("Z")]
    @test state.query.latent == [NodeID("U")]
    @test state.semantics.nodes[exposure].label == "A \"new\""
    @test state.layout[NodeID("Y")] == (1e-7, 3.0)
    @test length(state.semantics.edges) == 7
    @test any(edge -> edge.edge_type == Bidirected, state.semantics.edges)
    @test isempty(state.history.undo)

    apply_command!(state, AddNode(NodeID("other"), "path \\ and \$"; node_type=DAGMakie.Collider,
                                 position=(1.0, -2e18)))
    encoded = to_dagitty(state)
    decoded = from_dagitty(encoded)
    @test to_dagitty(decoded) == encoded
    @test decoded.semantics.order == state.semantics.order
    edge_signature(state) = Set((edge.src, edge.dst, edge.edge_type) for edge in state.semantics.edges)
    @test edge_signature(decoded) == edge_signature(state)
    @test decoded.layout == state.layout
    @test decoded.semantics.nodes[NodeID("other")].node_type == DAGMakie.Collider
    @test decoded.semantics.nodes[NodeID("other")].label == "path \\ and \$"
    @test isempty(from_dagitty("dag { }").semantics.order)
    @test_throws ArgumentError from_dagitty("dag { X -> Y; Y -> X }")
    @test_throws ArgumentError from_dagitty("dag { X -- Y }")
    @test_throws ArgumentError from_dagitty("dag { X [pos=\"1,NaN\"] }")
    @test_throws ArgumentError from_dagitty("dag { X [selected] }")
    @test_throws ArgumentError from_dagitty("dag { X -> }")
    @test_throws ArgumentError from_dagitty("dag { X [latent] -> Y }")
    @test_throws ArgumentError from_dagitty("dag { X -> Y [latent] -> Z }")
    @test_throws ArgumentError from_dagitty("dag { X @-> Y }")
    @test_throws ArgumentError from_dagitty("dag { X <-@ Y }")
    @test_throws ArgumentError from_dagitty("dag { \"node\" }")
    @test_throws ArgumentError from_dagitty("dag { X } X")
    @test_throws ArgumentError to_dagitty(DAGState(; graph_kind=:digraph))

    apply_command!(state, AddNode(NodeID("metadata"), "metadata";
                                 metadata=Dict(:check => (missing, :β, "\$x"))))
    code = to_julia_code(state)
    parsed = Meta.parseall(code)
    @test !any(ex -> Meta.isexpr(ex, (:error, :incomplete)), parsed.args)
    recreated = Base.include_string(Module(gensym(:DAGMakieExport)), code)
    exported = @test_logs (:warn, r"node metadata") to_dagitty(state)
    @test (@test_logs (:warn, r"node metadata") to_dagitty(recreated)) == exported
    @test recreated.semantics.nodes[NodeID("metadata")].metadata[:check] === (missing, :β, "\$x")
    @test isempty(recreated.history.undo)
    @test_throws ArgumentError to_julia_code(state; target=:unknown)

    causal_code = to_julia_code(state; target=:causaldynamics)
    @test !any(ex -> Meta.isexpr(ex, (:error, :incomplete)), Meta.parseall(causal_code).args)
    if Base.find_package("CausalDynamics") !== nothing
        sandbox = Module(gensym(:CausalDynamicsExport))
        graph = Base.include_string(sandbox, causal_code)
        @test CausalDynamics.get_prop(graph, :exposure) == [1]
        @test CausalDynamics.get_node_prop(graph, 1, :name) == Symbol("A old")
        latent = length(state.semantics.order) + 1
        @test CausalDynamics.get_node_prop(graph, latent, :latent)
        @test CausalDynamics.has_edge(graph, latent, 1)
        @test CausalDynamics.has_edge(graph, latent, 2)
    end
end

@testset "DAGitty interchange limits" begin
    state = from_dagitty("""
        dag {
            "α\\path" [source, label="A \\"quoted\\" path" + " \\dir"]
            "β" [target, label="two\\\\backslashes"]
            "α\\path" -> "β"
            "β" <-> "α\\path"
            U [unobserved]; Z [a]
        }
        """)
    α, β = NodeID("α\\path"), NodeID("β")
    @test state.query.exposure == [α]
    @test state.query.outcome == [β]
    @test state.query.latent == [NodeID("U")]
    @test state.query.conditioning == [NodeID("Z")]
    @test state.semantics.nodes[α].label == "A \"quoted\" path \\dir"
    @test state.semantics.nodes[β].label == "two\\\\backslashes"
    @test length(state.semantics.edges) == 2

    terminal = NodeID("trailing\\")
    apply_command!(state, AddNode(terminal, "ends in \\"))
    encoded = to_dagitty(state; strict=true)
    @test occursin("\"α\\path\"", encoded)
    @test occursin("label=\"two\\\\backslashes\"", encoded)
    @test from_dagitty(encoded).semantics.nodes[terminal].label == "ends in \\"

    apply_command!(state, SetNodeMetadata(α, Dict(:temporal_support => :pointwise)))
    apply_command!(state, AddEdge(NodeID("U"), α; metadata=Dict(:mechanism => :linear)))
    apply_command!(state, SetQuery(DAGQuery(; exposure=[α], outcome=[β],
        intervention_preview=[α], estimand=:direct)))
    @test_throws ArgumentError to_dagitty(state; strict=true)
    encoded = @test_logs (:warn, r"node metadata, edge metadata, intervention preview, estimand") to_dagitty(state)
    projected = from_dagitty(encoded)
    @test projected.query.estimand === :total
    @test isempty(projected.query.intervention_preview)
    @test state.query.estimand === :direct
    @test state.semantics.nodes[α].metadata[:temporal_support] === :pointwise

    for name in ("graph", "node", "constructor", "toString", "__proto__", "valueOf",
            "hasOwnProperty", "toLocaleString", "propertyIsEnumerable", "isPrototypeOf",
            "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__")
        @test_throws ArgumentError from_dagitty("dag { \"$name\" }")
        invalid = DAGState()
        apply_command!(invalid, AddNode(NodeID(name), "label"))
        @test_throws ArgumentError to_dagitty(invalid)
    end
    multiline = DAGState()
    apply_command!(multiline, AddNode(NodeID("X"), "line\nbreak"))
    @test_throws ArgumentError to_dagitty(multiline)
end

@testset "DAGitty preserves effective latent nodes" begin
    state = from_dagitty("dag { X [exposure]; Y [outcome]; U [latent]; U -> X; U -> Y; X -> Y }")
    v, u = NodeID("V"), NodeID("U")
    apply_command!(state, AddNode(v, "V"; node_type=DAGMakie.Latent))
    apply_command!(state, AddEdge(v, NodeID("X")))
    apply_command!(state, AddEdge(v, NodeID("Y")))

    text = to_dagitty(state; strict=true)
    @test occursin("\"U\" [latent, pos=", text)
    @test occursin("\"V\" [latent, dagmakie_type=Latent, pos=", text)
    restored = from_dagitty(text)
    @test restored.query.latent == [u, v]
    @test restored.semantics.nodes[u].node_type === DAGMakie.Observed
    @test restored.semantics.nodes[v].node_type === DAGMakie.Latent
    @test to_dagitty(restored; strict=true) == text
    @test state.query.latent == [u]
end

@testset "Editable Julia format" begin
    state = from_dagitty("dag { X [exposure]; Y [outcome]; X -> Y; X <-> Y }")
    apply_command!(state, AddNode(NodeID("metadata"), "metadata"; node_type=DAGMakie.Collider,
        metadata=Dict(:tuple => (missing, :β, typemax(UInt128), Float16(-Inf)),
            :matrix => [[1, 2], [3, 4]], :dict => Dict(Symbol("complex key") => true))))
    code = to_julia_code(state)
    recreated = from_julia_code(code)
    @test to_julia_code(recreated) == code
    @test isempty(recreated.history.undo)
    edited = from_julia_code(replace(code, "\"metadata\"; position" => "\"renamed\"; position"))
    @test edited.semantics.nodes[NodeID("metadata")].label == "renamed"
    @test_throws ArgumentError from_julia_code(code * "\nerror(\"Unexpected\")")
    @test_throws ArgumentError from_julia_code(replace(code, "(0.0, 0.0)" => "sin(0)"))
    @test_throws ArgumentError from_julia_code(replace(code, "\"metadata\"; position" => "string(1); position"))
    @test_throws ArgumentError from_julia_code(to_julia_code(state; target=:causaldynamics))

    for estimand in (:direct, :indirect)
        apply_command!(state, SetQuery(DAGQuery(; exposure=[NodeID("X")], outcome=[NodeID("Y")], estimand)))
        effect_code = to_julia_code(state)
        @test from_julia_code(effect_code).query.estimand === estimand
        @test Base.include_string(Module(gensym(:DAGMakieExport)), effect_code).query.estimand === estimand
    end

    empty_query_state = DAGState()
    apply_command!(empty_query_state, SetQuery(DAGQuery(; estimand=:indirect)))
    @test from_julia_code(to_julia_code(empty_query_state)).query.estimand === :indirect

    rolled = DAGState(; graph_kind=:digraph)
    id = NodeID("X")
    apply_command!(rolled, AddNode(id, "X"; position=(2.5, 4.0)))
    apply_command!(rolled, AddEdge(id, id; lag=2))
    apply_command!(rolled, SetQuery(DAGQuery(; intervention_preview=[id])))
    @test to_julia_code(from_julia_code(to_julia_code(rolled))) == to_julia_code(rolled)
end

@testset "@dag Julia export" begin
    state = from_dagitty("dag { X [exposure]; Y [outcome]; Z [a]; X -> Y; Z -> X; Z -> Y; X <-> Y }")
    code = to_julia_code(state; target=:dag)
    @test occursin("@dag begin", code)
    @test occursin("X → Y", code)
    @test occursin("X ↔ Y", code)
    @test occursin("exposure = X", code)
    @test occursin("outcome = Y", code)
    @test occursin("conditioning = Z", code)
    @test occursin("MoveNode(NodeID(\"X\")", code)
    @test !occursin("AddNode", code)
    restored = from_julia_code(code)
    @test restored.query.exposure == [NodeID("X")]
    @test restored.query.outcome == [NodeID("Y")]
    @test restored.query.conditioning == [NodeID("Z")]
    @test count(e -> e.edge_type == Directed, restored.semantics.edges) == 3
    @test count(e -> e.edge_type == Bidirected, restored.semantics.edges) == 1
    @test restored.layout[NodeID("X")] == state.layout[NodeID("X")]
    @test to_julia_code(restored; target=:dag) == code

    timed = @dag begin
        H(t) → S(t)
        H(t) → H(t+1)
        exposure = H
        outcome = S
    end
    apply_command!(timed, MoveNode(NodeID("H"), (1.0, 2.0)))
    apply_command!(timed, MoveNode(NodeID("S"), (3.0, 2.0)))
    timed_code = to_julia_code(timed; target=:dag)
    @test occursin("H(t) → S(t)", timed_code)
    @test occursin("H(t) → H(t+1)", timed_code)
    @test occursin("MoveNode(NodeID(\"H\"), (1.0, 2.0))", timed_code)
    timed_restored = from_julia_code(timed_code)
    @test timed_restored.semantics.graph_kind === :digraph
    @test timed_restored.layout[NodeID("H")] == (1.0, 2.0)

    timed_str = @dag begin
        "Host H"(t) → S(t)
        "Host H"(t) → "Host H"(t+1)
        exposure = "Host H"
        outcome = S
    end
    timed_str_code = to_julia_code(timed_str; target=:dag)
    @test occursin("\"Host H\"(t) → S(t)", timed_str_code)
    @test occursin("\"Host H\"(t) → \"Host H\"(t+1)", timed_str_code)
    timed_str_restored = from_julia_code(timed_str_code)
    @test timed_str_restored.semantics.graph_kind === :digraph
    @test to_julia_code(timed_str_restored; target=:dag) == timed_str_code

    rich = deepcopy(state)
    apply_command!(rich, AddNode(NodeID("meta"), "meta";
        metadata=Dict(:note => "x")))
    @test from_julia_code(to_julia_code(rich; target=:dag)).semantics.nodes[NodeID("meta")].metadata == Dict(:note => "x")
    @test occursin("AddNode", to_julia_code(rich; target=:dagmakie))
end
