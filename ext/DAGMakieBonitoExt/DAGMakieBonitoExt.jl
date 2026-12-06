# SPDX-License-Identifier: MIT
module DAGMakieBonitoExt

using DAGMakie
using Bonito: Bonito, App, DOM, Observable, Server, @js_str, on

include("protocol.jl")

const ASSETS = joinpath(pkgdir(DAGMakie), "assets", "studio")

function studio_observables(session, seed)
    studio = StudioSession(seed)
    commands = Observable("")
    responses = Observable(Bonito.JSON.json((; snapshot=studio_snapshot(studio))))
    on(session, commands) do raw
        responses[] = Bonito.JSON.json(studio_request(studio, raw))
    end
    return commands, responses, studio
end

function studio_app(initial::DAGState; panels = Function[], title::AbstractString = "Causal DAG Studio")
    # scm_notation.js first: pure helpers for rolled-SCM time indexing (issue #6).
    script = Bonito.JSCode([Bonito.JSString(
        read(joinpath(ASSETS, "scm_notation.js"), String) * "\n" *
        read(joinpath(ASSETS, "studio.js"), String),
    )])
    style = read(joinpath(ASSETS, "studio.css"), String)
    seed = deepcopy(initial)
    return App(; title = String(title)) do session
        commands, responses, studio = studio_observables(session, seed)
        host = DOM.div()
        Bonito.onload(session, host, js"""
            (element) => {
                $(script)
                mountStudio(element, $(commands), $(responses));
            }
        """)
        if isempty(panels)
            return DOM.div(DOM.style(style), host)
        end
        mounted = [panel(session, studio, commands, responses) for panel in panels]
        return DOM.div(
            DOM.style(style),
            DOM.div(host, mounted...; class = "dag-workbench-layout"),
        )
    end
end

function DAGMakie._dag_studio(::Val{:bonito}, state::DAGState, port::Int; panels = Function[], title::AbstractString = "Causal DAG Studio")
    1 <= port <= 65535 || throw(ArgumentError("Studio port must be between 1 and 65535."))
    return Server(studio_app(state; panels, title), "127.0.0.1", port)
end

end
