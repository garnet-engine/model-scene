require "spec"
require "../src/garnet-model-scene"

describe Garnet::Model::Scene::GraphAnimator do
  it "publishes blended poses and emits AnimationEvent and RootMotion world events during world.step" do
    nodes = [
      Garnet::Model::Node.new("root", nil, transform: Garnet::Math::Transform3D.new),
      Garnet::Model::Node.new("hip", 0, transform: Garnet::Math::Transform3D.new(Garnet::Math::Vec3.new(0_f32, 1_f32, 0_f32))),
    ]
    walk = Garnet::Model::Clip.new("walk", [
      Garnet::Model::Channel.translation(0, [0.seconds, 1.second], [
        Garnet::Math::Vec3.new(0_f32, 0_f32, 0_f32),
        Garnet::Math::Vec3.new(0_f32, 0_f32, 4_f32),
      ]),
    ])
    asset = Garnet::Model::Asset.new(nodes, clips: [walk])
    layer = Garnet::Animation::GraphLayer.new("base", "walk", [
      Garnet::Animation::StateNode.new("walk", Garnet::Animation::StateMotion.clip("walk"),
        [Garnet::Animation::ClipEvent.new(0.25, "footstep", "left")]),
    ])
    graph = Garnet::Animation::AnimationGraph.new([] of Garnet::Animation::ParameterDef, [layer])
    player = Garnet::Model::GraphPlayer.new(asset, graph, root_motion_node: 0)

    world = Garnet::World.new
    world.add_plugin(Garnet::Model::Scene::Plugin.new)
    entity = world.spawn(Garnet::Model::Scene::GraphAnimator.new(player))

    fired_events = [] of Garnet::Model::Scene::AnimationEvent
    fired_motion = [] of Garnet::Model::Scene::RootMotion
    world.schedule.add(:render, name: "test.capture") do |step_world, _|
      step_world.events(Garnet::Model::Scene::AnimationEvent) { |event| fired_events << event }
      step_world.events(Garnet::Model::Scene::RootMotion) { |event| fired_motion << event }
    end

    world.frame(0.5_f32)

    fired_events.size.should eq(1)
    fired_events.first.entity.should eq(entity)
    fired_events.first.name.should eq("footstep")
    fired_events.first.payload.should eq("left")
    fired_motion.size.should eq(1)
    fired_motion.first.delta.translation.z.should be_close(2.0_f32, 0.01_f32)
  end
end
