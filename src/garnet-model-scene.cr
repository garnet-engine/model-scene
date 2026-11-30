require "garnet-model"
require "garnet-scene"

module Garnet::Model::Scene
  # Publishes *pose* as the entity's `Scene::Components::Drawables3D`.
  def self.sync(entity : Entity, pose : Pose) : Nil
    entity << Garnet::Scene::Components::Drawables3D.new(pose.draws)
  end

  # Plays a model `Player` on an entity. See `Plugin`.
  struct Animator < Garnet::Component
    getter player : Player

    def initialize(@player : Player)
    end
  end

  # World event emitted once when a non-looping clip of an `Animator` finishes.
  record ClipFinished, entity : Garnet::Entity, clip : Clip

  # Plays every `Animator` entity in a world.
  #
  # ```
  # world.add_plugin(Garnet::Model::Scene::Plugin.new)
  # player = Garnet::Model::Player.new(asset)
  # player.play("idle", loop: true)
  # world.spawn(Garnet::Model::Scene::Animator.new(player), transform)
  # ```
  #
  # The `"model.animate"` system runs in `PostUpdate` (configurable). It
  # advances unpaused players by the frame delta, publishes their
  # `Drawables3D` and emits `ClipFinished` when a one-shot clip ends.
  class Plugin
    include Garnet::Plugin

    def initialize(*, @phase : Garnet::Schedule::Phase = :post_update, @order : Int32 = 0)
    end

    def build(world : Garnet::World) : Nil
      world.on_add(Animator) { |entity, animator| Scene.sync(entity, animator.player.pose) }
      world.query(Animator) { |entity, animator| Scene.sync(entity, animator.player.pose) }
      world.schedule.add(@phase, @order, name: "model.animate") { |w, seconds| animate(w, seconds) }
    end

    # Advances and publishes every unpaused animator by *seconds*.
    def animate(world : Garnet::World, seconds : Float32) : Nil
      delta = seconds.to_f64.seconds
      world.query(Animator) do |entity, animator|
        player = animator.player
        next if player.paused?
        was_finished = player.finished?
        player.advance(delta)
        Scene.sync(entity, player.pose)
        if !was_finished && player.finished? && (clip = player.clip)
          world.emit(ClipFinished.new(entity, clip))
        end
      end
    end
  end

  # Drives one player for one entity.
  #
  # DEPRECATED: Add an `Animator` component and install `Plugin` instead.
  class Binding
    # Holds the playhead in addition to `Player#paused?`.
    property? paused = false

    def initialize(@entity : Entity, @player : Player)
      publish
    end

    # Publishes the player's current pose.
    def publish : Nil
      Scene.sync(@entity, @player.pose)
    end

    # Publishes the pose at *time* without moving the playhead.
    def preview(time : Time::Span) : Nil
      Scene.sync(@entity, @player.asset.pose(time, clip: @player.clip, loop: @player.looping?))
    end

    # Advances by *delta* and publishes.
    def advance(delta : Time::Span) : Nil
      return if paused? || @entity.dead?
      @player.advance(delta)
      publish
    end

    # Registers a system advancing this binding.
    def install(schedule : Schedule, phase : Schedule::Phase = :update, order : Int32 = 0)
      schedule.add(phase, order) { |_, seconds| advance(seconds.to_f64.seconds) }
    end
  end
end
