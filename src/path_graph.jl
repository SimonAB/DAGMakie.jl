# SPDX-License-Identifier: MIT
"""
    path_graph_data(graph; witness=Int[], blocked=Int[])

Return display data for a supplied process, interval, marginalised or sampled
mixed graph. SCC colours and witness annotations are graphical decorations;
no separation or causal identification is performed.
"""
function path_graph_data(graph; witness=Int[], blocked=Int[])
    g = graph.directed
    labels = String.(graph.labels)
    length(labels) == nv(g) || throw(ArgumentError("Graph labels must match vertices."))
    components = strongly_connected_components(g)
    membership = zeros(Int, nv(g))
    for (i, component) in enumerate(components), v in component
        membership[v] = i
    end
    return (; directed=g, bidirected=collect(graph.bidirected), labels,
        components=membership, witness=Int.(witness), blocked=Int.(blocked),
        kind=graph.kind)
end

"""
    dagplot_path_graph(graph; witness=Int[], blocked=Int[], kwargs...)

Draw a supplied path graph, colouring strongly connected components and marking
vertices of an externally checked open walk or blocked triple. Accept the same
plot keywords as `dagplot`. Acyclified graphs must be supplied separately and
are never used to change mechanisms.
"""
function dagplot_path_graph(graph; witness=Int[], blocked=Int[], kwargs...)
    d = path_graph_data(graph; witness, blocked)
    palette = [:steelblue, :seagreen, :slateblue, :darkgoldenrod, :teal]
    colours = [v in blocked ? :firebrick : v in witness ? :darkorange :
        palette[mod1(d.components[v], length(palette))] for v in 1:nv(d.directed)]
    markers = [marker_for_value_representation(n.value_representation) for n in graph.nodes]
    g = isempty(d.bidirected) ? d.directed : MixedGraph(d.directed, d.bidirected)
    options = (; labels=d.labels, node_color=colours, node_marker=markers)
    # A directed layout has no ordering information for a bidirected clique.
    n = nv(d.directed)
    if n >= 3 && !haskey(kwargs,:layout) && !haskey(kwargs,:layout_mode) &&
            (ne(d.directed) == 0 || d.kind in (:process,:augmented,:acyclification))
        positions = [Point2f(1.4cospi(2i/n),sinpi(2i/n)) for i in 0:n-1]
        options = (; options..., layout=positions)
    end
    return dagplot(g; merge(options,(; kwargs...))...)
end
