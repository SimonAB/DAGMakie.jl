@testset "Supplied path graph display" begin
    g = SimpleDiGraph(3)
    add_edge!(g,1,2); add_edge!(g,2,1); add_edge!(g,2,3)
    pg = (; directed=g, bidirected=[(1,3)], labels=[:P,:I,:M], kind=:process,
        nodes=[(;value_representation=:state) for _ in 1:3])
    d = path_graph_data(pg;witness=[1,2,3],blocked=[2])
    @test d.components[1] == d.components[2]
    @test d.components[2] != d.components[3]
    @test d.bidirected == [(1,3)]
    @test d.witness == [1,2,3]
    @test ne(g) == 3
end
