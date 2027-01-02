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

    mediated = DAGMakie.@dag begin
        X → M → Y
        X → Y
        exposure = X
        outcome = Y
        intervention_preview = [X, M]
        estimand = :direct
    end
    @test mediated.query.estimand === :direct
    @test mediated.query.intervention_preview == [NodeID("X"), NodeID("M")]

    indirect = DAGMakie.@dag begin
        X → M → Y
        exposure = X
        outcome = Y
        intervention_preview = M
        estimand = :indirect
    end
    @test indirect.query.estimand === :indirect
    @test indirect.query.intervention_preview == [NodeID("M")]

    total = DAGMakie.@dag begin
        X → Y
        exposure = X
        outcome = Y
        estimand = :total
    end
    @test total.query.estimand === :total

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
            "a → error(\"this must never run\")" => "endpoint",
            "a → @eval error(\"this must never run\")" => "endpoint",
            "a -> begin b; c end" => "arrow",
            "a → b\noutcome = string(b)" => "literal",
            "a → b\nmisspelt_role = b" => "query role",
            "a → b\nestimand = :bogus" => "estimand",
            "a → b\nestimand = direct" => "estimand",
            "a → b\nestimand = :direct\nestimand = :indirect" => "Duplicate estimand",
            "a → b\nintervention_preview = missing_name" => "Unknown node ID",
            "a → b\nintervention_preview = [a, a]" => "unique",
            "a → b\nintervention_preview = a\nintervention_preview = b" => "already declared",
            "H(t+1) → H(t)" => "backwards",
            "H → S(t)" => "mix",
            "H(t+1.5) → S(t)" => "endpoint",
            "H(t) → H(t)" => "itself",
            "H(t)\nH(t)" => "Duplicate node",
            "X ↔ X" => "itself",
            "X ↔ Y ↔ Z" => "binary",
            "A → B ↔ C" => "bidirected",
            "X <--> X" => "itself",
            "X <--> Y <--> Z" => "binary",
            "A → B <--> C" => "bidirected",
            "X(t) ↔ Y(t)" => "time-indexed",
            "X(t) <--> Y(t)" => "time-indexed",
            "bidirected(X(t), Y)" => "time-indexed",
        ]
            failure = rejected_dag(source)
            @test failure isa ArgumentError
            @test occursin(message, sprint(showerror, failure))
        end
    end

    @testset "Bidirected confounding arcs" begin
        confounded = DAGMakie.@dag begin
            X → Y
            X ↔ Y
            exposure = X
            outcome = Y
        end
        @test confounded.semantics.graph_kind === :dag
        @test length(confounded.semantics.edges) == 2
        directed = only(e for e in confounded.semantics.edges if e.edge_type === Directed)
        bidirected = only(e for e in confounded.semantics.edges if e.edge_type === Bidirected)
        @test (directed.src.value, directed.dst.value, directed.lag) == ("X", "Y", nothing)
        @test Set((bidirected.src.value, bidirected.dst.value)) == Set(["X", "Y"])
        @test bidirected.lag === nothing
        # Plotting path lifts bidirected edges onto MixedGraph.
        graph, _ = DAGMakie._state_plot_inputs(confounded, (;))
        @test graph isa MixedGraph
        @test length(bidirected_edges(graph)) == 1

        ascii = DAGMakie.@dag begin
            treatment → outcome
            bidirected(treatment, outcome)
        end
        @test count(e -> e.edge_type === Bidirected, ascii.semantics.edges) == 1
        @test ne(derive_graph(ascii).graph) == 1

        ascii_op = DAGMakie.@dag begin
            X → Y
            X <--> Y
            exposure = X
            outcome = Y
        end
        unicode_edges = Set(
            (e.edge_type, Set((e.src.value, e.dst.value))) for e in confounded.semantics.edges
        )
        @test Set(
            (e.edge_type, Set((e.src.value, e.dst.value))) for e in ascii_op.semantics.edges
        ) == unicode_edges

        string_form = DAGMakie.@dag """
            X -> Y
            X <-> Y
            exposure = X
            outcome = Y
        """
        @test string_form.semantics.graph_kind === :dag
        @test length(string_form.semantics.edges) == 2
        @test count(e -> e.edge_type === Bidirected, string_form.semantics.edges) == 1
        @test string_form.query.exposure == [NodeID("X")]
        @test string_form.query.outcome == [NodeID("Y")]
        @test Set(
            (e.edge_type, Set((e.src.value, e.dst.value))) for e in string_form.semantics.edges
        ) == unicode_edges

        # `<->` inside `"..."` and `"""..."""` literals must not be rewritten into an operator.
        quoted = DAGMakie.@dag """
            "A <-> B" -> C
        """
        @test only(quoted.semantics.edges).src.value == "A <-> B"

        triple_quoted = DAGMakie.@dag """
            \"\"\"A <-> B\"\"\" -> C
            C <-> D
        """
        @test Set((e.src.value, e.dst.value, e.edge_type) for e in triple_quoted.semantics.edges) == Set([
            ("A <-> B", "C", Directed),
            ("C", "D", Bidirected),
        ])
        @test DAGMakie._dag_rewrite_ascii_bidirected("\"\"\"X <-> Y\"\"\" <-> Z") ==
            "\"\"\"X <-> Y\"\"\" ↔ Z"

        wrapped = DAGMakie.@dag """
        begin
            U -> V
            U <-> V
        end
        """
        @test count(e -> e.edge_type === Bidirected, wrapped.semantics.edges) == 1

        @test_throws ArgumentError DAGMakie._dag_authoring_block_from_string("dag { X <-> Y }")

        function rejected_dag_string(source)
            expression = Meta.parse("DAGMakie.@dag \"\"\"\n$source\n\"\"\"")
            return try
                Core.eval(@__MODULE__, expression)
                nothing
            catch failure
                failure isa LoadError ? failure.error : failure
            end
        end
        for (source, message) in [
            "X <-> X" => "itself",
            "X <-> Y <-> Z" => "binary",
            "A -> B <-> C" => "bidirected",
            "X <--> X" => "itself",
            "X <--> Y <--> Z" => "binary",
            "A → B <--> C" => "bidirected",
        ]
            failure = rejected_dag_string(source)
            @test failure isa ArgumentError
            @test occursin(message, sprint(showerror, failure))
        end
    end

    @testset "Time-indexed edges set lag and digraph kind" begin
        feedback = DAGMakie.@dag begin
            R(t) → H(t) → S(t)
            R(t) → S(t)
            H(t) → H(t+1)
            S(t) → S(t+1)
            S(t) → H(t+1)
            exposure = H
            outcome = S
        end
        @test feedback.semantics.graph_kind === :digraph
        @test feedback.semantics.order == NodeID.(["R", "H", "S"])
        lags = Set((e.src.value, e.dst.value, e.lag) for e in feedback.semantics.edges)
        @test lags == Set([
            ("R", "H", 0),
            ("H", "S", 0),
            ("R", "S", 0),
            ("H", "H", 1),
            ("S", "S", 1),
            ("S", "H", 1),
        ])
        @test feedback.query.exposure == [NodeID("H")]
        @test feedback.query.outcome == [NodeID("S")]

        ascii_timed = DAGMakie.@dag begin
            H(t) -> S(t+1)
            exposure = H(t)
            outcome = S(t)
        end
        @test ascii_timed.semantics.graph_kind === :digraph
        @test only(ascii_timed.semantics.edges).lag == 1
        @test ascii_timed.query.exposure == [NodeID("H")]
        @test ascii_timed.query.outcome == [NodeID("S")]

        contemporaneous = DAGMakie.@dag begin
            R(t) → H(t) → S(t)
        end
        @test contemporaneous.semantics.graph_kind === :dag
        @test all(e -> e.lag == 0, contemporaneous.semantics.edges)

        timed_strings = DAGMakie.@dag begin
            "Host H"(t) → "State S"(t)
            "Host H"(t) → "Host H"(t+1)
            exposure = "Host H"(t)
            outcome = "State S"
        end
        @test timed_strings.semantics.graph_kind === :digraph
        @test Set((e.src.value, e.dst.value, e.lag) for e in timed_strings.semantics.edges) == Set([
            ("Host H", "State S", 0),
            ("Host H", "Host H", 1),
        ])
        @test timed_strings.query.exposure == [NodeID("Host H")]
        @test timed_strings.query.outcome == [NodeID("State S")]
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
