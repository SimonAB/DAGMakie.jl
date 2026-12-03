# SPDX-License-Identifier: MIT

@testset "DAG state and commands" begin
    x, u, y = NodeID.(("x", "u", "y"))
    state = DAGState()
    apply_command!(state, AddNode(x, "Exposure"; position = (1, -2)))
    apply_command!(state, AddNode(u, "Unobserved"; node_type = Latent))
    apply_command!(state, AddNode(y, "Outcome"; position = (4, 2)))
    apply_command!(state, AddEdge(x, y))
    apply_command!(state, AddEdge(x, u; edge_type = Bidirected))
    apply_command!(state, SetQuery(DAGQuery(exposure = [x], outcome = [y], latent = [u])))

    @testset "Atomic rejection" begin
        revision = state.revision
        @test_throws ArgumentError apply_command!(state, AddEdge(y, x))
        @test_throws ArgumentError apply_command!(state, MoveNode(x, (NaN, 0)))
        @test_throws ArgumentError apply_command!(state, RemoveNode(u); expected_revision = revision - 1)
        @test state.revision == revision
        @test length(state.history.undo) == revision
        @test state.layout[x] == (1, -2)
        @test ne(derive_graph(state).graph) == 1
    end

    @testset "Layout revisions and history" begin
        semantic_revision = state.semantic_revision
        semantics = state.semantics
        moved = apply_command!(state, MoveNode(x, (2, -3)))
        @test moved.layout_changed && !moved.semantics_changed && !moved.query_changed
        @test state.semantics === semantics
        @test state.semantic_revision == semantic_revision
        @test state.layout[x] == (2, -3)
        @test node_state(state, x).position == (2, -3)
        apply_command!(state, Undo())
        @test state.layout[x] == (1, -2)
        apply_command!(state, Redo())
        @test state.layout[x] == (2, -3)
        @test state.semantic_revision == semantic_revision

        apply_command!(state, RemoveNode(u))
        derived = derive_graph(state)
        @test derived.id_to_idx == Dict(x => 1, y => 2)
        @test has_edge(derived.graph, derived.id_to_idx[x], derived.id_to_idx[y])
        @test isempty(state.query.latent)
        @test length(state.semantics.edges) == 1
        apply_command!(state, Undo())
        @test state.semantics.order == [x, u, y]
        @test state.query.latent == [u]
        @test length(state.semantics.edges) == 2

        apply_command!(state, RenameNode(y, "Response"))
        y_renamed = NodeID("Response")
        @test !haskey(state.semantics.nodes, y)
        @test state.semantics.nodes[y_renamed].label == "Response"
        @test state.semantics.order == [x, u, y_renamed]
        @test state.layout[y_renamed] == (4.0, 2.0)
        @test state.query.outcome == [y_renamed]
        @test any(e -> e.src == x && e.dst == y_renamed, state.semantics.edges)
        @test_throws ArgumentError apply_command!(state, RenameNode(y_renamed, x.value))
        @test isempty(state.history.redo)

        apply_command!(state, Undo())
        @test haskey(state.semantics.nodes, y)
        @test !haskey(state.semantics.nodes, y_renamed)
        @test state.query.outcome == [y]
        apply_command!(state, Redo())
        @test haskey(state.semantics.nodes, y_renamed)
        @test state.query.outcome == [y_renamed]
    end

    @testset "Static rendering" begin
        _, _, empty_plot = dagplot(DAGState())
        @test isempty(empty_plot[:node_pos][])

        apply_command!(state, MoveNode(u, (0, 1)))
        figure, _, plot = dagplot(state)
        @test plot[:node_pos][] == [Point2f(2, -3), Point2f(0, 1), Point2f(4, 2)]
        @test occursin("<svg", sprint(show, MIME("image/svg+xml"), figure))

        _, _, coloured = dagplot(state; color_by = :ancestors)
        @test coloured[:node_pos][] == plot[:node_pos][]

        apply_command!(state, SetQuery(DAGQuery(intervention_preview = [NodeID("Response")])))
        _, _, preview = dagplot(state)
        @test ne(preview[1][]) == 0
        @test ne(derive_graph(state).graph) == 1
    end
end
