# SPDX-License-Identifier: MIT

@testset "Declarative DAG authoring" begin
    state = DAGMakie.@dag begin
        habitat → grazing → recruitment
        habitat → recruitment
        habitat
        U
        exposure = grazing
        outcome = recruitment
        conditioning = (habitat,)
    end

    @test state isa DAGState
    @test state.semantics.order == NodeID.(["habitat", "grazing", "recruitment", "U"])
    @test [(edge.src.value, edge.dst.value) for edge in state.semantics.edges] ==
        [("habitat", "grazing"), ("grazing", "recruitment"), ("habitat", "recruitment")]
    @test state.query.exposure == [NodeID("grazing")]
    @test state.query.outcome == [NodeID("recruitment")]
    @test state.query.conditioning == [NodeID("habitat")]
    @test isempty(state.query.latent)
    @test node_state(state, NodeID("U")).node_type === Observed
    @test allunique(values(state.layout))
    @test isempty(state.history.undo)

    ascii = DAGMakie.@dag begin
        habitat -> grazing -> "Host recruitment"
        outcome = "Host recruitment"
    end
    @test ascii.query.outcome == [NodeID("Host recruitment")]
    @test [(edge.src.value, edge.dst.value) for edge in ascii.semantics.edges] ==
        [("habitat", "grazing"), ("grazing", "Host recruitment")]

    @testset "Reject malformed and invalid declarations" begin
        function rejected_dag(source)
            expression = Meta.parse("DAGMakie.@dag begin\n$source\nend")
            return try
                Core.eval(@__MODULE__, expression)
                nothing
            catch failure
                failure isa LoadError ? failure.error : failure
            end
        end
        for (source, message) in [
            "a → b\nb → a" => "cycle",
            "a → a" => "itself",
            "a → b\na → b" => "exists",
            "a\n\"a\"" => "Duplicate node",
            "a → b\na\n\"a\"" => "Duplicate node",
            "a → b\nexposure = a\nexposure = b" => "already declared",
            "a → b\nconditioning = [a, a]" => "unique",
            "a → b\noutcome = missing_name" => "Unknown node ID",
            "a → error(\"this must never run\")" => "arrow",
            "a → @eval error(\"this must never run\")" => "arrow",
            "a -> begin b; c end" => "arrow",
            "a → b\noutcome = string(b)" => "literal",
            "a → b\nmisspelt_role = b" => "query role",
        ]
            failure = rejected_dag(source)
            @test failure isa ArgumentError
            @test occursin(message, sprint(showerror, failure))
        end
    end
end

@testset "Inspect editable graph assumptions" begin
    state = DAGMakie.@dag begin
        a → b
        exposure = a
        outcome = b
    end
    report = DAGMakie.inspect_model(state)
    @test report.graph_kind === :dag
    @test report.provenance === :untracked
    @test report.query isa NamedTuple
    @test report.query.exposure == [NodeID("a")]
    @test report.query.estimand === :total
    @test only(report.edges).lag === nothing
    @test first(report.nodes).temporal_support === nothing
    @test first(report.nodes).referent_id === nothing
    @test first(report.nodes).value_representation === nothing
    @test report.authoring_defaults.node_type === Observed
    empty!(report.query.exposure)
    @test state.query.exposure == [NodeID("a")]

    apply_command!(state, RenameNode(NodeID("a"), "renamed"))
    renamed = DAGMakie.inspect_model(state)
    @test first(renamed.nodes).id == only(renamed.query.exposure) == NodeID("renamed")
    @test only(renamed.edges).src == NodeID("renamed")
    @test first(report.nodes).id == NodeID("a")

    existing = DAGState(; graph_kind=:digraph)
    apply_command!(existing, AddNode(NodeID("a"), "A";
        node_type=Latent, metadata=Dict(:value_representation => :interval_summary)))
    existing_report = DAGMakie.inspect_model(existing)
    @test existing_report.provenance === :untracked
    @test existing_report.graph_kind === :digraph
    @test only(existing_report.nodes).node_type === Latent
    @test only(existing_report.nodes).value_representation === :interval_summary
    @test isempty(existing_report.query.latent)
end

@testset "Authoring uses canonical query validation" begin
    state = DAGMakie.@dag begin
        a → b
        exposure = a
        outcome = b
        latent = a
    end
    @test state.query.exposure == state.query.latent == [NodeID("a")]
    result = evaluate_query(state)
    @test result.status === :unsupported
    @test only(result.diagnostics) == "Exposure, outcome and conditioning nodes must be observed."
end
