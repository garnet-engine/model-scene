require "garnet-model"
require "garnet-scene"

module Garnet::Model::Scene
  # Publishes *pose* as the entity's `Scene::Components::Drawables3D`.
  #
  # When *pose*'s underlying `Model::Asset` carries LOD tiers (pre-cooked from
  # a `.glb` artifact or generated via `Asset#with_lods`), publishes a multi-LOD
  # `Drawables3D.with_lods` with hysteresis, distant mipmap bias, small-object
  # culling, and coarse shadow-caster LODs configured by *lod_config*.
  def self.sync(entity : Entity, pose : Pose, *,
                lod_config : Garnet::Scene::AutoLODConfig3D = Garnet::Scene::AutoLODConfig3D.new) : Nil
    if pose.has_lods?
      levels = pose.lod_chain.map_with_index do |tier, idx|
        tier_draws = if idx >= 2 && lod_config.distant_mip_bias > 0_f32
                       bias = lod_config.distant_mip_bias * (idx - 1)
                       tier.draws.map do |draw|
                         Garnet::Graphics::Draw3D.new(
                           draw.mesh, draw.transform,
                           material: Garnet::Scene.bias_material_lod(draw.material, bias),
                           surface: draw.surface, skin: draw.skin,
                           highlighted: draw.highlighted?, morph_weights: draw.morph_weights,
                         )
                       end
                     else
                       tier.draws
                     end
        Garnet::Scene::Components::LODDrawablesLevel3D.new(tier_draws, tier.min_screen_fraction, tier.error)
      end
      entity << Garnet::Scene::Components::Drawables3D.with_lods(
        levels,
        hysteresis: lod_config.hysteresis,
        cull_fraction: lod_config.cull_fraction,
        shadow_lod_bias: lod_config.shadow_lod_bias,
        shadow_cull_fraction: lod_config.shadow_cull_fraction,
      )
    else
      entity << Garnet::Scene::Components::Drawables3D.new(pose.draws)
    end
  end

  # Plays a model `Player` on an entity. See `Plugin`.
  struct Animator < Garnet::Component
    getter player : Player

    def initialize(@player : Player)
    end
  end

  # Plays a multi-layer `GraphPlayer` (state machines, blend spaces, bone masks,
  # root motion, IK) on an entity. See `Plugin`.
  struct GraphAnimator < Garnet::Component
    getter player : GraphPlayer

    def initialize(@player : GraphPlayer)
    end
  end

  # World event emitted once when a non-looping clip of an `Animator` finishes.
  record ClipFinished, entity : Garnet::Entity, clip : Clip

  # World event emitted whenever a `GraphAnimator` crosses an animation state event.
  record AnimationEvent, entity : Garnet::Entity, layer : String, state : String, name : String, payload : String?, time : Float64

  # World event emitted when a `GraphAnimator` with `root_motion_node` extracts non-zero motion.
  record RootMotion, entity : Garnet::Entity, delta : RootMotionDelta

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

    def initialize(*, @phase : Garnet::Schedule::Phase = :post_update, @order : Int32 = 0,
                   @lod_config : Garnet::Scene::AutoLODConfig3D = Garnet::Scene::AutoLODConfig3D.new)
    end

    def build(world : Garnet::World) : Nil
      world.on_add(Animator) { |entity, animator| Scene.sync(entity, animator.player.pose, lod_config: @lod_config) }
      world.query(Animator) { |entity, animator| Scene.sync(entity, animator.player.pose, lod_config: @lod_config) }
      world.on_add(GraphAnimator) { |entity, animator| Scene.sync(entity, animator.player.pose, lod_config: @lod_config) }
      world.query(GraphAnimator) { |entity, animator| Scene.sync(entity, animator.player.pose, lod_config: @lod_config) }
      world.schedule.add(@phase, @order, name: "model.animate") { |w, seconds| animate(w, seconds) }
    end

    # Advances and publishes every unpaused animator and graph animator by *seconds*.
    def animate(world : Garnet::World, seconds : Float32) : Nil
      delta = seconds.to_f64.seconds
      world.query(Animator) do |entity, animator|
        player = animator.player
        next if player.paused?
        was_finished = player.finished?
        player.advance(delta)
        Scene.sync(entity, player.pose, lod_config: @lod_config)
        if !was_finished && player.finished? && (clip = player.clip)
          world.emit(ClipFinished.new(entity, clip))
        end
      end
      world.query(GraphAnimator) do |entity, animator|
        player = animator.player
        next if player.paused?
        events, motion = player.advance(delta)
        Scene.sync(entity, player.pose, lod_config: @lod_config)
        events.each do |event|
          world.emit(AnimationEvent.new(entity, event.layer, event.state, event.name, event.payload, event.time))
        end
        if motion.translation.length > 1e-6_f32 || motion.rotation.w < 0.999999_f32
          world.emit(RootMotion.new(entity, motion))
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
