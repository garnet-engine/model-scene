require "spec"
require "../src/garnet-model-scene"

it "publishes the model from the selected phase and previews without moving its playhead" do
  world = Garnet::World.new(fixed_seconds: 0.25_f32, max_fixed_steps: 2)
  entity = world.create
  mesh = Garnet::Model::Geometry.revolve([Garnet::Math::Vec2.new(1_f32, 0_f32), Garnet::Math::Vec2.new(1_f32, 1_f32)])
  primitive = Garnet::Model::Primitive.new(mesh)
  asset = Garnet::Model::Asset.new([Garnet::Model::Node.new("joint", nil, [primitive])])
  channel = Garnet::Model::Channel.translation(0, [0.seconds, 1.second], [Garnet::Math::Vec3.new, Garnet::Math::Vec3.new(1_f32, 0_f32, 0_f32)])
  player = Garnet::Model::Player.new(asset)
  player.play(Garnet::Model::Clip.new("move", [channel]))
  adapter = Garnet::Model::Scene::Binding.new(entity, player)
  adapter.install(world.schedule, :fixed_update)
  world.schedule.advance(0.375_f32)
  player.time.should eq(0.25.seconds)
  playback = entity[Garnet::Scene::Components::Drawables3D]
  adapter.paused = true
  adapter.preview(0.75.seconds)
  world.schedule.advance(0.125_f32)
  player.time.should eq(0.25.seconds)
  playback.each { |draw| draw.transform[0, 3].should eq(0.25_f32) }
  preview = [] of Garnet::Graphics::Draw3D
  entity[Garnet::Scene::Components::Drawables3D].each { |draw| preview << draw }
  preview.size.should eq(1)
  preview.first.transform[0, 3].should eq(0.75_f32)
  preview.first.mesh.positions.should be(mesh.positions)
end
