#version 430 core

// One workgroup per block, one lane per instance. Count all visible triangles
// before writing any indices so an oversized block can use the full mesh.
layout(local_size_x = 256) in;
layout(std430, binding = 7) buffer Scratch {
	uint data[]; // source indices, per-instance masks and clip flags, then the index count
};
layout(std430, binding = 6) writeonly buffer IndexBuffer {
	uint indices[];
};
uniform int triangleCount;
uniform int masksStart;
uniform int countStart;
uniform int instanceCount;
uniform int first;
shared uint sums[256];

uint sourceIndex(uint i) {
	return (data[i / 2u] >> ((i & 1u) * 16u)) & 65535u;
}

void main() {
	uint lane = gl_LocalInvocationID.x;
	uint words = (uint(triangleCount) + 31u) / 32u;
	uint begin = uint(masksStart) + lane * (words + 1u);
	uint count = 0u;
	bool full = false;
	if (lane < uint(instanceCount)) {
		for (uint i = 0u; i < words; ++i) count += bitCount(data[begin + i]);
		// Animated units are absent from the capture. They and clipped or
		// completely occluded units need their full mesh when the view changes.
		full = count == 0u || data[begin + words] != 0u;
		if (full) count = uint(triangleCount);
	}
	// A prefix sum keeps both instance order and coplanar face order intact.
	sums[lane] = count;
	barrier();
	for (uint step = 1u; step < 256u; step *= 2u) {
		uint left = lane >= step ? sums[lane - step] : 0u;
		barrier();
		sums[lane] += left;
		barrier();
	}

	if (lane == 255u) data[uint(countStart)] = 3u * sums[lane];
	if (3u * sums[255] > indices.length() || lane >= uint(instanceCount)) return;
	// The original local vertex index fits in the low half of the element.
	uint instance = (lane + uint(first)) << 16u;
	uint dest = 3u * (sums[lane] - count);
	for (uint i = 0u; i < words; ++i) {
		uint remaining = uint(triangleCount) - i * 32u;
		uint mask = full ? (0xFFFFFFFFu >> (32u - min(32u, remaining))) : data[begin + i];
		while (mask != 0u) {
			uint src = 3u * (i * 32u + uint(findLSB(mask)));
			indices[dest++] = sourceIndex(src) | instance;
			indices[dest++] = sourceIndex(src + 1u) | instance;
			indices[dest++] = sourceIndex(src + 2u) | instance;
			mask &= mask - 1u;
		}
	}
}
