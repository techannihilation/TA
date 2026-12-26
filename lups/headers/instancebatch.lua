-- Indexed geometry and a growable instance stream. Keep all three buffers
-- attached so Recoil can reuse its VAO between submissions.
local Batch = {}
Batch.__index = Batch

function Batch.new(vertices, indices, layout, vertexLayout)
  local self = setmetatable({capacity = 0, count = 0, data = {}, layout = layout}, Batch)
  self.vertices = gl.GetVBO(GL.ARRAY_BUFFER, false)
  vertexLayout = vertexLayout or {{id = 0, name = "corner", size = 2}}
  local stride = 0
  for i = 1, #vertexLayout do stride = stride + vertexLayout[i].size end
  self.vertices:Define(#vertices / stride, vertexLayout)
  self.vertices:Upload(vertices)
  self.indices = gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false)
  self.indices:Define(#indices)
  self.indices:Upload(indices)
  self.indexCount = #indices
  return self
end

function Batch:Reserve(count)
  if count <= self.capacity then return false end
  if self.vao then self.vao:Delete() end
  if self.instances then self.instances:Delete() end
  self.capacity = math.max(16, count, self.capacity * 2)
  self.instances = gl.GetVBO(GL.ARRAY_BUFFER, true)
  self.instances:Define(self.capacity, self.layout)
  self.vao = gl.GetVAO()
  self.vao:AttachVertexBuffer(self.vertices)
  self.vao:AttachIndexBuffer(self.indices)
  self.vao:AttachInstanceBuffer(self.instances)
  return true
end

function Batch:Draw()
  self.vao:DrawElements(GL.TRIANGLES, self.indexCount, 0, self.count)
end

function Batch:Delete()
  if self.vao then self.vao:Delete() end
  if self.instances then self.instances:Delete() end
  self.indices:Delete()
  self.vertices:Delete()
end

return Batch
