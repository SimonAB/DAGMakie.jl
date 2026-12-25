# SPDX-License-Identifier: MIT

@testset "dagplot_reduced" begin
    @testset "SimpleDiGraph transitive reduction and title warning" begin
        g = SimpleDiGraph(3)
        add_edge!(g, 1, 2)
        add_edge!(g, 2, 3)
        add_edge!(g, 1, 3)  # redundant transitive edge

        # transitive_reduction = false keeps all edges and exact title
        fig0, ax0, p0 = dagplot_reduced(g; labels = ["Z", "X", "Y"], title = "Triangle")
        @test fig0 isa Makie.Figure
        @test ax0 isa Makie.Axis
        @test ne(p0[1][]) == 3
        @test has_edge(p0[1][], 1, 3)
        @test ax0.title[] == "Triangle"

        # transitive_reduction = true removes 1 -> 3 and appends non-causal warning
        fig1, ax1, p1 = dagplot_reduced(
            g;
            transitive_reduction = true,
            labels = ["Z", "X", "Y"],
            title = "Triangle",
        )
        @test fig1 isa Makie.Figure
        @test ax1 isa Makie.Axis
        @test ne(p1[1][]) == 2
        @test has_edge(p1[1][], 1, 2)
        @test has_edge(p1[1][], 2, 3)
        @test !has_edge(p1[1][], 1, 3)
        @test ax1.title[] == "Triangle (visual-only transitive reduction; not causally equivalent)"

        # Default title when title === nothing still carries warning
        fig2, ax2, p2 = dagplot_reduced(g; transitive_reduction = true)
        @test fig2 isa Makie.Figure
        @test ne(p2[1][]) == 2
        @test occursin("visual-only transitive reduction; not causally equivalent", ax2.title[])

        # Opt-out via warn_noncausal = false
        fig3, ax3, p3 = dagplot_reduced(
            g;
            transitive_reduction = true,
            warn_noncausal = false,
            title = "Triangle",
        )
        @test fig3 isa Makie.Figure
        @test ne(p3[1][]) == 2
        @test ax3.title[] == "Triangle"
    end

    @testset "Diamond and chain transitive reductions" begin
        diamond = SimpleDiGraph(4)
        add_edge!(diamond, 1, 2)
        add_edge!(diamond, 1, 3)
        add_edge!(diamond, 2, 4)
        add_edge!(diamond, 3, 4)
        add_edge!(diamond, 1, 4)

        _, _, p_diamond = dagplot_reduced(diamond; transitive_reduction = true)
        @test ne(p_diamond[1][]) == 4
        @test !has_edge(p_diamond[1][], 1, 4)
        @test has_edge(p_diamond[1][], 1, 2)
        @test has_edge(p_diamond[1][], 1, 3)
        @test has_edge(p_diamond[1][], 2, 4)
        @test has_edge(p_diamond[1][], 3, 4)

        chain = SimpleDiGraph(4)
        add_edge!(chain, 1, 2)
        add_edge!(chain, 2, 3)
        add_edge!(chain, 3, 4)
        add_edge!(chain, 1, 3)
        add_edge!(chain, 1, 4)

        _, _, p_chain = dagplot_reduced(chain; transitive_reduction = true)
        @test ne(p_chain[1][]) == 3
        @test has_edge(p_chain[1][], 1, 2)
        @test has_edge(p_chain[1][], 2, 3)
        @test has_edge(p_chain[1][], 3, 4)
        @test !has_edge(p_chain[1][], 1, 3)
        @test !has_edge(p_chain[1][], 1, 4)
    end

    @testset "MixedGraph preserves bidirected edges" begin
        mg = mixed_graph(3, [(1, 2), (2, 3), (1, 3)], [(1, 3)])

        fig0, ax0, p0 = dagplot_reduced(mg; labels = ["X", "M", "Y"], title = "Mixed")
        @test fig0 isa Makie.Figure
        @test ne(p0[1][]) == 3
        @test has_edge(p0[1][], 1, 3)
        @test ax0.title[] == "Mixed"

        fig_dir, ax_dir, _ = dagplot_reduced(
            mg.directed;
            transitive_reduction = true,
            labels = ["X", "M", "Y"],
        )
        @test fig_dir isa Makie.Figure

        fig1, ax1, p1 = dagplot_reduced(
            mg;
            transitive_reduction = true,
            labels = ["X", "M", "Y"],
            title = "Mixed",
        )
        @test fig1 isa Makie.Figure
        @test ne(p1[1][]) == 2
        @test has_edge(p1[1][], 1, 2)
        @test has_edge(p1[1][], 2, 3)
        @test !has_edge(p1[1][], 1, 3)
        @test ax1.title[] == "Mixed (visual-only transitive reduction; not causally equivalent)"
        # Bidirected arc + arrowhead scatter plots are drawn alongside directed graphplot
        @test length(ax1.scene.plots) > length(ax_dir.scene.plots)
        # Input MixedGraph is not mutated
        @test ne(mg) == 3
        @test has_bidirected_edge(mg, 1, 3)
    end

    @testset "Cyclic graph is left unchanged" begin
        cyclic = SimpleDiGraph(3)
        add_edge!(cyclic, 1, 2)
        add_edge!(cyclic, 2, 1)
        add_edge!(cyclic, 2, 3)

        fig, ax, p = dagplot_reduced(cyclic; transitive_reduction = true, title = "Cyclic")
        @test fig isa Makie.Figure
        @test ne(p[1][]) == 3
        @test ax.title[] == "Cyclic"
    end
end
