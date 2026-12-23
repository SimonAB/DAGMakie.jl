# SPDX-License-Identifier: MIT

"""
Core types for DAGMakie.jl

Defines types for specifying DAG structure, node properties, and edge properties
with causal diagram semantics.
"""

# =============================================================================
# Node Types
# =============================================================================

"""
    NodeType

Enumeration of node types in causal diagrams.

# Values
- `Observed`: Measured variable (filled circle)
- `Latent`: Unmeasured variable (hollow circle or dashed outline)
- `Treatment`: Treatment/exposure variable (thick stroke)
- `Outcome`: Outcome variable (emphasised stroke)
- `Instrument`: Instrumental variable
- `Confounder`: Confounding variable
- `Mediator`: Mediating variable
- `Collider`: Collider variable
- `EffectMeasure`: Causal-effect node on an IDAG (not a factual outcome)
- `SwigFixed`: Fixed half of a SWIG split node (intervened value)
"""
@enum NodeType begin
    Observed
    Latent
    Treatment
    Outcome
    Instrument
    Confounder
    Mediator
    Collider
    EffectMeasure
    SwigFixed
end

const _NODE_TYPE_BY_NAME = Dict(string(v) => v for v in instances(NodeType))
_parse_enum(::Type{NodeType}, s::AbstractString) = get(_NODE_TYPE_BY_NAME, s, nothing)

"""
    NodeSpec

Specification for a single node in a DAG.

# Fields
- `label::String`: Display label for the node
- `type::NodeType`: Type of node (determines styling)
- `color`: Override colour (`nothing` = use type default)
- `size::Union{Real, Tuple, Nothing}`: Override size (nothing = use default;
  a `(width, height)` tuple is passed through to Makie for non-square markers)
"""
struct NodeSpec
    label::String
    type::NodeType
    color
    size::Union{Real, Tuple, Nothing}
    marker::Union{Symbol, Char, Nothing}
end

"""
    NodeSpec(label; type=Observed, color=nothing, size=nothing, marker=nothing)

Create a node specification with the given label and optional properties.

# Examples
```julia
NodeSpec("X")  # Simple observed node
NodeSpec("U", type=Latent)  # Latent/unobserved node
NodeSpec("A", type=Treatment, color=:blue)  # Treatment with custom colour
```
"""
function NodeSpec(label::AbstractString; 
    type::NodeType = Observed,
    color = nothing,
    size::Union{Real, Tuple, Nothing} = nothing,
    marker::Union{Symbol, Char, Nothing} = nothing
)
    return NodeSpec(String(label), type, color, size, marker)
end

# =============================================================================
# Edge Types
# =============================================================================

"""
    EdgeType

Enumeration of edge types in causal diagrams.

# Values
- `Directed`: Standard directed edge (→)
- `Bidirected`: Bidirected edge for unmeasured confounding (↔)
- `Undirected`: Undirected edge (—)
- `Modifier`: Pedagogical annotation that one variable modifies an effect
  (dash-dot; **not** an input to d-separation)
"""
@enum EdgeType begin
    Directed
    Bidirected
    Undirected
    Modifier
end

const _EDGE_TYPE_BY_NAME = Dict(string(v) => v for v in instances(EdgeType))
_parse_enum(::Type{EdgeType}, s::AbstractString) = get(_EDGE_TYPE_BY_NAME, s, nothing)

"""
    EdgeSpec

Specification for a single edge in a DAG.

# Fields
- `src::Int`: Source node index
- `dst::Int`: Destination node index
- `type::EdgeType`: Type of edge
- `color`: Override colour
- `width::Union{Real, Nothing}`: Override line width
- `style::Union{Symbol, Nothing}`: Line style (:solid, :dash, :dot, etc.)
- `label::Union{String, Nothing}`: Optional edge label
"""
struct EdgeSpec
    src::Int
    dst::Int
    type::EdgeType
    color
    width::Union{Real, Nothing}
    style::Union{Symbol, Nothing}
    label::Union{String, Nothing}
end

"""
    EdgeSpec(src, dst; type=Directed, color=nothing, width=nothing, style=nothing, label=nothing)

Create an edge specification.

# Examples
```julia
EdgeSpec(1, 2)  # Simple directed edge
EdgeSpec(1, 2, type=Bidirected)  # Bidirected edge (unmeasured confounding)
EdgeSpec(1, 2, style=:dash)  # Dashed edge
```
"""
function EdgeSpec(src::Int, dst::Int;
    type::EdgeType = Directed,
    color = nothing,
    width::Union{Real, Nothing} = nothing,
    style::Union{Symbol, Nothing} = nothing,
    label::Union{String, Nothing} = nothing
)
    return EdgeSpec(src, dst, type, color, width, style, label)
end

# =============================================================================
# DAG Specification
# =============================================================================

"""
    DAGSpec

Complete specification for a causal DAG visualisation.

# Fields
- `graph::AbstractGraph`: The underlying graph structure
- `nodes::Vector{NodeSpec}`: Node specifications (one per vertex)
- `edges::Vector{EdgeSpec}`: Edge specifications (overrides for specific edges)
- `title::Union{String, Nothing}`: Optional title for the DAG
"""
struct DAGSpec{G <: Graphs.AbstractGraph}
    graph::G
    nodes::Vector{NodeSpec}
    edges::Vector{EdgeSpec}
    title::Union{String, Nothing}
end

"""
    DAGSpec(g; node_labels=nothing, node_types=nothing, title=nothing)

Create a DAG specification from a graph with optional node labels and types.

# Arguments
- `g::AbstractGraph`: The graph structure
- `node_labels::Union{Vector{String}, Nothing}`: Labels for each node
- `node_types::Union{Vector{NodeType}, NodeType, Nothing}`: Types for nodes
- `title::Union{String, Nothing}`: Optional title

# Examples
```julia
model = @dag begin
    X → M → Y
end
g = derive_graph(model).graph

# Simple specification with labels
spec = DAGSpec(g, node_labels=["X", "M", "Y"])

# Specification with node types
spec = DAGSpec(g,
    node_labels=["Treatment", "Mediator", "Outcome"],
    node_types=[Treatment, Mediator, Outcome]
)
```
"""
function DAGSpec(g::Graphs.AbstractGraph;
    node_labels::Union{Vector{<:AbstractString}, Nothing} = nothing,
    node_types::Union{Vector{NodeType}, NodeType, Nothing} = nothing,
    title::Union{String, Nothing} = nothing
)
    n = Graphs.nv(g)
    
    # Create default labels if not provided
    labels = if node_labels === nothing
        [string(i) for i in 1:n]
    else
        @assert length(node_labels) == n "Number of labels must match number of nodes"
        String.(node_labels)
    end
    
    # Create node types
    types = if node_types === nothing
        fill(Observed, n)
    elseif node_types isa NodeType
        fill(node_types, n)
    else
        @assert length(node_types) == n "Number of node types must match number of nodes"
        node_types
    end
    
    # Create node specs
    nodes = [NodeSpec(labels[i], type=types[i]) for i in 1:n]
    
    # No edge overrides by default
    edges = EdgeSpec[]
    
    return DAGSpec(g, nodes, edges, title)
end

# =============================================================================
# Convenience constructors
# =============================================================================

"""
    node(label; kwargs...)

Shorthand for creating a NodeSpec.
"""
node(label::AbstractString; kwargs...) = NodeSpec(label; kwargs...)

"""
    edge(src, dst; kwargs...)

Shorthand for creating an EdgeSpec.
"""
edge(src::Int, dst::Int; kwargs...) = EdgeSpec(src, dst; kwargs...)

# =============================================================================
# Default styling for node types
# =============================================================================

struct _NodeTypeStyle
    color::Any
    marker::Symbol
    strokewidth::Float64
    strokecolor::Any
    label_color::Any
end

const _NODE_TYPE_STYLES = Dict{NodeType, _NodeTypeStyle}(
    Observed      => _NodeTypeStyle(COLOR_NEUTRAL_FILL,    :circle,  1.0,                 COLOR_NEUTRAL_STROKE,  COLOR_ROLE_LABEL),
    Latent        => _NodeTypeStyle(:gray,                 :circle,  2.0,                 :gray,                 COLOR_ROLE_LABEL),
    Treatment     => _NodeTypeStyle(COLOR_EXPOSURE_FILL,   :circle,  TREATMENT_STROKEWIDTH, COLOR_EXPOSURE_STROKE, COLOR_ROLE_LABEL),
    Outcome       => _NodeTypeStyle(COLOR_OUTCOME_FILL,    :circle,  OUTCOME_STROKEWIDTH, COLOR_OUTCOME_STROKE,  COLOR_ROLE_LABEL),
    Instrument    => _NodeTypeStyle(NODE_COLOR_CONFOUNDER, :diamond, 1.0,                 :black,                :white),
    Confounder    => _NodeTypeStyle(NODE_COLOR_CONFOUNDER, :circle,  1.0,                 :black,                :white),
    Mediator      => _NodeTypeStyle(NODE_COLOR_MEDIATOR,   :circle,  1.0,                 :black,                :white),
    Collider      => _NodeTypeStyle(:mediumpurple,         :circle,  1.0,                 :black,                :white),
    EffectMeasure => _NodeTypeStyle(NODE_COLOR_EFFECT,     :rect,    1.0,                 :black,                :white),
    SwigFixed     => _NodeTypeStyle(NODE_COLOR_SWIG_FIXED, :rect,    2.0,                 COLOR_NEUTRAL_STROKE,  COLOR_ROLE_LABEL),
)

"""
    default_node_color(type::NodeType)

Return the default colour for a given node type.
"""
default_node_color(type::NodeType) = _NODE_TYPE_STYLES[type].color

"""
    default_node_marker(type::NodeType)

Return the default marker for a given node type.
"""
default_node_marker(type::NodeType) = _NODE_TYPE_STYLES[type].marker

"""
    default_node_strokewidth(type::NodeType)

Return the default stroke width for a given node type.
"""
default_node_strokewidth(type::NodeType) = _NODE_TYPE_STYLES[type].strokewidth

"""
    default_node_strokecolor(type::NodeType)

Return the default outline colour for a given node type.
"""
default_node_strokecolor(type::NodeType) = _NODE_TYPE_STYLES[type].strokecolor

"""
    default_node_label_color(type::NodeType)

Return the default in-node label colour for a given node type.
"""
default_node_label_color(type::NodeType) = _NODE_TYPE_STYLES[type].label_color
