# SPDX-License-Identifier: MIT
module DAGMakieBonitoExt

using DAGMakie
using Bonito: Bonito, App, DOM, Observable, Server, @js_str, on

include("protocol.jl")

const ASSETS = joinpath(pkgdir(DAGMakie), "assets", "studio")

# scm_notation.js must precede studio.js (issue #6).
studio_js_assets() = [joinpath(ASSETS, "scm_notation.js"), joinpath(ASSETS, "studio.js")]

function studio_observables(session, seed)
    studio = StudioSession(seed)
    commands = Observable("")
    responses = Observable(Bonito.JSON.json((; snapshot=studio_snapshot(studio))))
    on(session, commands) do raw
        responses[] = Bonito.JSON.json(studio_request(studio, raw))
    end
    return commands, responses, studio
end

function studio_app(initial::DAGState; panels = Function[], title::AbstractString = "Causal DAG Studio",
                    observation = nothing, observation_monochrome::Bool = false)
    script = Bonito.JSCode([Bonito.JSString(join(read.(studio_js_assets(), String), "\n"))])
    style = read(joinpath(ASSETS, "studio.css"), String)
    seed = deepcopy(initial)
    view = Bonito.JSON.json(DAGMakie._observation_view(seed, observation, observation_monochrome))
    palette = Bonito.JSON.json(DAGMakie._observation_palette(observation_monochrome))
    return App(; title = String(title)) do session
        commands, responses, studio = studio_observables(session, seed)
        host = DOM.div()
        Bonito.onload(session, host, js"""
            (element) => {
                $(script)
                mountStudio(element, $(commands), $(responses), JSON.parse($(view)), JSON.parse($(palette)));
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

function DAGMakie._dag_studio(::Val{:bonito}, state::DAGState, port::Int; kwargs...)
    1 <= port <= 65535 || throw(ArgumentError("Studio port must be between 1 and 65535."))
    return Server(studio_app(state; kwargs...), "127.0.0.1", port)
end

end
