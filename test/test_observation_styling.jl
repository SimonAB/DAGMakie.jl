# SPDX-License-Identifier: MIT

@testset "Observation roles and visit annotation" begin
    roles = [:outcome, :auxiliary, :recording, :record]
    styles = observation_style.(roles)
    @test length(unique(getproperty.(styles, :color))) == 3
    @test styles[2].color == styles[4].color
    statuses = [:structural, :missing, :recorded]
    records = [observation_style(:record; status, selected = j < 3) for (j, status) in enumerate(statuses)]
    mono = [observation_style(:record; status, selected = j < 3, monochrome = true)
            for (j, status) in enumerate(statuses)]
    @test getproperty.(records, :suffix) == [" ◆", " ×", " ●"]
    @test getproperty.(mono, :suffix) == getproperty.(records, :suffix)
    @test length(unique(getproperty.(records, :strokecolor))) == 3
    @test all(==(first(mono).strokecolor), getproperty.(mono, :strokecolor))
    @test getproperty.(mono, :selected) == [true, true, false]
    @test mono[1].strokewidth > mono[3].strokewidth
    @test_throws ArgumentError observation_style(:prediction)
    @test_throws ArgumentError observation_style(:record; status = :imputed)

    state = from_dagitty("dag { Y [exposure]; X [outcome]; Y -> X; Y -> S; R -> S }")
    record = NodeID("S")
    annotations = Dict(record => (; role = :record, status = :missing, selected = true))
    baseline = (; code = to_julia_code(state), dagitty = to_dagitty(state),
                graph = derive_graph(state).graph, revision = state.revision)
    query = evaluate_query(state)
    view = DAGMakie._observation_view(state, annotations, true)
    @test only(values(view)) == mono[2]
    @test_throws ArgumentError DAGMakie._observation_view(state, Dict(NodeID("wrong") => (; role = :record)), false)
    @test to_julia_code(state) == baseline.code
    @test to_dagitty(state) == baseline.dagitty
    @test derive_graph(state).graph == baseline.graph
    @test state.revision == baseline.revision
    annotated_query = evaluate_query(state)
    @test annotated_query.status == query.status
    @test annotated_query.causal_edges == query.causal_edges
    @test annotated_query.adjustment_sets == query.adjustment_sets
end

@testset "Observation styling on a declared temporal unrolling" begin
    referent = CausalDynamics.ReferentSpec(:animal; identity_criterion = :organisational_continuity)
    spec = CausalDynamics.TemporalDAGSpec(;
        nodes = [
            CausalDynamics.TemporalNodeSpec(:Y; value_representation = :state, referent),
            CausalDynamics.TemporalNodeSpec(:R),
            CausalDynamics.TemporalNodeSpec(:S; value_representation = :interval_summary),
        ],
        edges = [(:Y, :Y, 1), (:Y, :S, 0), (:R, :S, 0), (:S, :R, 1)],
    )
    unrolling = CausalDynamics.unroll_temporal_dag(spec, 2)
    _, _, plain = dagplot_temporal(unrolling)
    branch = Dict(:Y => :outcome, :R => :recording, :S => :record)
    statuses = Dict(0 => :structural, 1 => :missing, 2 => :recorded)
    styles = [observation_style(branch[v]; status = v === :S ? statuses[t] : nothing,
                                 selected = t in (0, 1))
              for (v, t) in unrolling.index_node]
    _, _, annotated = dagplot_temporal(unrolling;
        node_color = getproperty.(styles, :color),
        node_strokecolor = getproperty.(styles, :strokecolor),
        node_strokewidth = getproperty.(styles, :strokewidth),
    )
    @test annotated[:node_marker][] == plain[:node_marker][]
    @test get_node_positions(annotated) == get_node_positions(plain)
    @test annotated[:node_strokewidth][] == getproperty.(styles, :strokewidth)
    after = CausalDynamics.unroll_temporal_dag(spec, 2)
    @test after.index_node == unrolling.index_node
    @test after.graph == unrolling.graph
    @test first(after.spec.nodes).referent_id === :animal
end
