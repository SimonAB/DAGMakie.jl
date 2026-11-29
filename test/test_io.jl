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
    @test decoded.layout == state.layout
    @test decoded.semantics.nodes[NodeID("other")].node_type == DAGMakie.Collider
    @test decoded.semantics.nodes[NodeID("other")].label == "path \\ and \$"
    @test isempty(from_dagitty("dag { }").semantics.order)
    @test_throws ArgumentError from_dagitty("dag { X -> Y; Y -> X }")
    @test_throws ArgumentError from_dagitty("dag { X -- Y }")
    @test_throws ArgumentError from_dagitty("dag { X [pos=\"1,NaN\"] }")
    @test_throws ArgumentError from_dagitty("dag { X [selected] }")
    @test_throws ArgumentError from_dagitty("dag { X -> }")
    @test_throws ArgumentError from_dagitty("dag { X } X")
    @test_throws ArgumentError to_dagitty(DAGState(; graph_kind=:digraph))

    apply_command!(state, AddNode(NodeID("metadata"), "metadata";
                                 metadata=Dict(:check => (missing, :β, "\$x"))))
    code = to_julia_code(state)
    parsed = Meta.parseall(code)
    @test !any(ex -> Meta.isexpr(ex, (:error, :incomplete)), parsed.args)
    recreated = Base.include_string(Module(gensym(:DAGMakieExport)), code)
    @test to_dagitty(recreated) == to_dagitty(state)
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
