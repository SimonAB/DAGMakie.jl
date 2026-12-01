# SPDX-License-Identifier: MIT

"""
    dag_studio(state::DAGState=DAGState(); port=8090)

Serve an editable SVG diagram at `http://127.0.0.1:port` and return the
Bonito server. Each browser session starts with its own copy of the graph.
Load `Bonito` to activate the editor, and load `CairoMakie` for SVG and PDF
downloads. Close the server with `close(server)`.
"""
function dag_studio(state::DAGState=DAGState(); port::Int=8090, panels=Function[], title::AbstractString="Causal DAG Studio")
    return _dag_studio(Val(:bonito), state, port; panels, title)
end

_dag_studio(::Val, state, port; kwargs...) = throw(ArgumentError("Load Bonito before starting DAG Studio."))
_studio_export(::Val, state, format) = throw(ArgumentError("Load CairoMakie to export a figure."))
