require "spec"
require "../src/garnet-model-scene"

describe Garnet::Model::Scene::Plugin do
  it "animates every Animator in PostUpdate and emits ClipFinished once" do
    mesh = Garnet::Model::Geometry.revolve([Garnet::Math::Vec2.new(1_f32, 0_f32), Garnet::Math::Vec2.new(1_f32, 1_f32)])
    channel = Garnet::Model::Channel.translation(0, [0.seconds, 1.second], [Garnet::Math::Vec3.new, Garnet::Math::Vec3.new(1_f32, 0_f32, 0_f32)])
    clip = Garnet::Model::Clip.new("move", [channel])
    asset = Garnet::Model::Asset.new([Garnet::Model::Node.new("joint", nil, [Garnet::Model::Primitive.new(mesh)])], clips: [clip])
    world = Garnet::World.new
    world.add_plugin(Garnet::Model::Scene::Plugin.new)
    players = Array(Garnet::Model::Player).new(2) { Garnet::Model::Player.new(asset).tap(&.play("move")) }
    entities = players.map { |player| world.spawn(Garnet::Model::Scene::Animator.new(player)) }
    players[1].pause
    done = [] of Garnet::Entity
    world.schedule.add(:render, name: "test.done") do |w, _|
      w.events(Garnet::Model::Scene::ClipFinished) { |event| done << event.entity }
    end
    world.frame(0.5_f32)
    entities[0][Garnet::Scene::Components::Drawables3D].each { |draw| draw.transform[0, 3].should eq(0.5_f32) }
    players[1].time.should eq(Time::Span.zero)
    3.times { world.frame(0.5_f32) }
    done.should eq([entities[0]])
    world.schedule.systems.map(&.name).should contain("model.animate")
  end
end
