# Model scene playback

Add the local `garnet-model-scene` shard and require it alongside your model
loader. Install the plugin; each entity with an `Animator` plays its model
player.

```crystal
world.add_plugin(Garnet::Model::Scene::Plugin.new)
player = Garnet::Model::Player.new(asset)
player.play("idle", loop: true)
pilot = world.spawn(Garnet::Model::Scene::Animator.new(player), transform)

world.schedule.add(:update, name: "game.landing") do |w, _|
  w.events(Garnet::Model::Scene::ClipFinished) { |event| land(event.entity) if event.clip.name == "jump" }
end
```

- The `"model.animate"` system runs in `PostUpdate` (pass `phase:` to change
  it). It advances every unpaused player by the frame delta and publishes the
  pose's local draws as `Scene::Components::Drawables3D`. Scene extraction
  composes those draws with the entity and its ancestors.
- Adding an `Animator` publishes the current pose immediately.
- When a one-shot clip finishes, `ClipFinished(entity, clip)` is emitted once.
- For multi-layer animation graphs (state machines, blend spaces, bone masks, root motion, IK), attach `GraphAnimator.new(graph_player)`. The `"model.animate"` system advances it, publishes the pose, and emits `AnimationEvent` and `RootMotion` world events.
- Change clips with `player.play(clip_or_name, loop:, fade: 140.milliseconds)`;
  hold with `player.pause`; jump with `player.seek(time)`.

For manual sampling, call
`Garnet::Model::Scene.sync(actor, asset.pose(time, clip: clip))`. When the
asset carries LOD tiers (pre-cooked from a `.glb` artifact or generated via
`Asset#with_lods`), `sync` and `Plugin` automatically publish a multi-tier
`Scene::Components::Drawables3D.with_lods` with screen-space LOD selection,
distant mipmap bias, and coarse shadow-caster LODs.

`Binding.new(actor, player)` with `binding.install(schedule)` still works but
is deprecated: each binding needs its own registration. `binding.preview(time)`
samples the active clip without moving the playhead.

## Shared player contract

Spine instances, Lottie players, Effekseer instances and Model players share
one playback shape:

| Method | Meaning |
| --- | --- |
| `advance(delta : Time::Span)` | Moves the playhead unless paused. `Float32` seconds overloads are deprecated. |
| `paused?`, `pause`, `resume` | Every player starts unpaused. |
| `seek(time : Time::Span)` | Moves the playhead without reporting events. |
| `play(name, loop: false)` | Plays once unless `loop: true` (Spine and Model clips). |

Durations such as Spine mixes and queue delays and Model fades are also
`Time::Span`.
