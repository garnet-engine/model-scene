require "spec"
require "../src/garnet-model-scene"

private def dense_grid(cells : Int32 = 16) : Garnet::Graphics::Mesh3D
  positions = [] of Float32
  uvs = [] of Float32
  normals = [] of Float32
  indices = [] of UInt32
  stride = cells + 1
  stride.times do |row|
    stride.times do |col|
      x = (col.to_f32 / cells - 0.5_f32) * 2.0_f32
      z = (row.to_f32 / cells - 0.5_f32) * 2.0_f32
      positions << x << 0_f32 << z
      uvs << (col.to_f32 / cells) << (row.to_f32 / cells)
      normals << 0_f32 << 1_f32 << 0_f32
    end
  end
  cells.times do |row|
    cells.times do |col|
      a = (row * stride + col).to_u32
      b = a + 1_u32
      c = a + stride.to_u32
      d = c + 1_u32
      indices << a << c << b << b << c << d
    end
  end
  Garnet::Graphics::Mesh3D.new(
    Garnet::Graphics::Stream(Float32).new(positions),
    Garnet::Graphics::Stream(UInt32).new(indices),
    uvs: Garnet::Graphics::Stream(Float32).new(uvs),
    normals: Garnet::Graphics::Stream(Float32).new(normals),
  )
end

describe "Garnet::Model::Scene LOD syncing" do
  it "publishes multi-tier LOD Drawables3D when Model::Asset has LODs and switches tiers by distance" do
    world = Garnet::World.new
    scene = Garnet::Scene.new
    root = world.spawn
    camera = world.spawn(
      Garnet::Scene::Components::Camera3D.perspective(1.0_f32, near: 0.1_f32, far: 400_f32),
      Garnet::Scene::Components::Transform3D.look_at(Garnet::Math::Vec3.new(0_f32, 1_f32, 4_f32), Garnet::Math::Vec3.zero),
    )
    target = Garnet::Graphics::RenderTarget.new(1280, 720)

    hi_mesh = dense_grid(16)
    node = Garnet::Model::Node.new("prop", nil, [Garnet::Model::Primitive.new(hi_mesh)])
    asset = Garnet::Model::Asset.new([node]).with_lods(
      Garnet::Model::LODSettings.new(ratios: [1.0_f32, 0.4_f32, 0.15_f32], min_triangles: 100)
    )

    entity = world.spawn(Garnet::Scene::Components::Transform3D.new(0_f32, 0_f32, 0_f32))
    root << entity
    Garnet::Model::Scene.sync(entity, asset.pose)

    drawables = entity[Garnet::Scene::Components::Drawables3D]
    drawables.has_lods?.should be_true
    drawables.lod_count.should eq(3)

    near_frame = scene.extract_3d(root, camera, target)
    (near_frame.draws[0].mesh.indices.size // 3).should eq(512)

    entity << Garnet::Scene::Components::Transform3D.new(0_f32, 0_f32, -55_f32)
    far_frame = scene.extract_3d(root, camera, target)
    (far_frame.draws[0].mesh.indices.size // 3).should be < 512
  end
end
