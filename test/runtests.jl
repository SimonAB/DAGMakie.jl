# SPDX-License-Identifier: MIT

using Test
using DAGMakie
using Graphs
using CairoMakie
using Logging
import CausalDynamics
using Makie: Point2f

@testset "DAGMakie.jl" begin
    include("test_path_graph.jl")
    include("test_types.jl")
    include("test_state.jl")
    include("test_io.jl")
    include("test_authoring.jl")
    include("test_tldraw_io.jl")
    include("test_auto_align.jl")
    include("test_layout.jl")
    include("test_temporal_layout.jl")
    include("test_hierarchical_layout.jl")
    include("test_semantic_glyphs.jl")
    include("test_temporal_smart.jl")
    include("test_utils.jl")
    include("test_bidirected.jl")
    include("test_node_styling.jl")
    include("test_observation_styling.jl")
    include("test_paths.jl")
    include("test_highlighting.jl")
    include("test_interventions.jl")
    include("test_dagplot.jl")
    include("test_dagplot_reduced.jl")
    include("test_visual_grammar.jl")
    include("test_smart.jl")
    include("test_perf.jl")
    include("test_causalinference_ext.jl")
    include("test_identification_query.jl")
    include("test_scm_notation.jl")
    if Base.find_package("Bonito") !== nothing
        include("test_studio_protocol.jl")
    end
    if get(ENV, "UNIT_STRESS", "0") == "1" || get(ENV, "CI", "false") == "true"
        include("test_aqua.jl")
    end
end
