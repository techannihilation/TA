//shader version is added via widget

#ifdef CUS_PACKED_MESH
	// A packed draw pulls both attributes and instance data from storage.
	uvec3 bonesInfo;
	uvec4 instData;
#else
	layout (location = 0) in vec3 pos;
	layout (location = 1) in vec3 inputNormal;
	layout (location = 2) in vec3 T;
	layout (location = 3) in vec3 B;
	layout (location = 4) in vec4 uv;
	layout (location = 5) in uvec3 bonesInfo;
	layout (location = 6) in uvec4 instData;
#endif
layout(std430, binding = 6) readonly buffer NormalBuffer { uint normalTable[]; };
vec3 normal;
#define pieceIndex ((bonesInfo.x & 0xFFu) | ((bonesInfo.z & 0xFFu) << 8u))

// u32 matOffset
// u32 uniOffset
// u32 low 11 bits: team or custom palette index
// u32 bind pose offset

//__QUATERNIONDEFS__

#if defined(CUS_PACKED_MESH) || defined(CUS_COPY_MESH)
	// Reuse a single copy of Recoil's vertex attributes across the formation.
	struct MeshVertex {
		vec4 position, normal, tangent, bitangent, uv;
		uvec4 bones;
	};
	uniform int packedBase;
	#ifdef CUS_COPY_MESH
		layout(std430, binding = 4) writeonly buffer Mesh { MeshVertex vertices[]; };
	#else
		layout(std430, binding = 4) readonly buffer Mesh { MeshVertex vertices[]; };
		layout(std430, binding = 5) readonly buffer Instances { uvec4 instances[]; };
	#endif
#endif

#ifdef CUS_MARK_VISIBLE
	flat out int visibilityInstance;
	layout(std430, binding = 7) buffer Scratch { uint data[]; };
	uniform int triangleCount;
	uniform int masksStart;
#endif

#ifdef CUS_CAPTURE
	uniform float sampleTime;
	layout(std430, binding = 5) readonly buffer Snapshot { vec4 poseData[]; };
	uniform int poseStride;
	uniform vec2 sampleOffset;
#else
	#define sampleTime timeInfo.w
#endif

Transform SamplePose(uint offset) {
	return Lerp(transforms[offset], transforms[offset + 1u], sampleTime);
}

struct SUniformsBuffer {
	uint composite1; // u8 drawFlag, u8 unused1, u16 id
	uint composite2; // u8 teamID, u8 unused2, u16 unused3
	uint unused4;
	uint unused5;

	float maxHealth;
	float health;
	float unused6;
	float unused7;

	vec4 drawPos;
	vec4 speed;
	vec4[4] userDefined; //can't use float[16] because float in arrays occupies 4 * float space
};

layout(std140, binding=1) readonly buffer UniformsBuffer {
	SUniformsBuffer uni[];
};

// Unit Uniforms:
#define UNITUNIFORMS uni[instData.y]
#define UNITID (UNITUNIFORMS.composite1 >> 16)
#define TREADOFFSET uni[instData.y].speed.w

%%GLOBAL_NAMESPACE%%

%%VERTEX_GLOBAL_NAMESPACE%%

/***********************************************************************/
#line 10010

/***********************************************************************/
// Options in use
#define OPTION_SHADOWMAPPING 0
#define OPTION_NORMALMAPPING 1
#define OPTION_SHIFT_RGBHSV 2
#define OPTION_VERTEX_AO 3
#define OPTION_FLASHLIGHTS 4

#define OPTION_TREADS_ARM 5
#define OPTION_TREADS_CORE 6

#define OPTION_HEALTH_TEXTURING 7
#define OPTION_HEALTH_DISPLACE 8
#define OPTION_HEALTH_TEXRAPTORS 9

#define OPTION_MODELSFOG 10

#define OPTION_TREEWIND 11

#define OPTION_TREADS_LEG 13

%%GLOBAL_OPTIONS%%

/***********************************************************************/
// Definitions
#define BITMASK_FIELD(value, pos) ((uint(value) & (1u << uint(pos))) != 0u)

#define NORM2SNORM(value) (value * 2.0 - 1.0)
#define SNORM2NORM(value) (value * 0.5 + 0.5)


uniform int drawPass = 1;
//BITS:
//1: deferred/forward,
//2: opaque/alpha
//3: reflection
//4: refraction
//5: shadows

/***********************************************************************/
//[0]-healthMix, 0.0 for full health, ~0.8 for max damage
//[1]-healthMod, customparams.healthlookmod, 0.4 for scavengers
//[2]-vertDisplacement, for scavs, its min(10.0, 5.5 + (footprintx+footprintz) /12 )
//[3]-tracks speed = floor(4 * speed + 0.5) / 4
uniform float baseVertexDisplacement = 0.0; // this is for the scavengers,
const float vertexDisplacement = 6.0; // Strength of vertex displacement on health change
const float treadsvelocity = 0.5;
#line 10200

const int bitOptions = CUS_MATERIAL_OPTIONS;
#ifdef CUS_CONSTANT_NORMAL
	uniform vec3 atlasNormal;
#endif
//int bitOptions = 1 +  2 + 8 + 16 + 128 + 256 + 512;

//uniform vec4 clipPlane2 = vec4(0.0, 0.0, 0.0, 1.0); //water clip plane
uniform vec4 clipPlane0 = vec4(0.0, 0.0, 0.0, 1.0); //water clip plane


/***********************************************************************/
// Varyings
out Data {
	// this amount of varyings is already more than we can handle safely
	//vec4 modelVertexPos;
	CUS_SAMPLE vec3 pieceVertexPosOrig;
	CUS_SAMPLE vec4 worldVertexPos; //.w contains cloakTime
	// TBN matrix components
	CUS_SAMPLE vec3 worldNormal;
	#ifdef CUS_CONSTANT_NORMAL
		CUS_SAMPLE vec3 lightingNormal;
	#else
		CUS_SAMPLE vec3 worldTangent;
		CUS_SAMPLE vec3 worldBitangent;
	#endif

	CUS_SAMPLE vec2 uvCoords;
	flat uint paletteAndSelection;
	#ifdef CUS_CONSTRUCTION
		CUS_SAMPLE vec3 buildPos;
		flat vec4 buildParams;
	#endif
	CUS_SAMPLE float selectionFacing;

	// shadowPosition
	CUS_SAMPLE vec4 shadowVertexPos;

	//vec3 debugvarying; // for passing through debug garbage
	// auxilary varyings
	CUS_SAMPLE float aoTerm;
	CUS_SAMPLE float fogFactor;
	flat float selfIllumMod;
	flat float healthFraction;
	flat int unitID;
	flat vec3 userDefined2;

};


/***********************************************************************/
// Misc functions

float simFrame = (timeInfo.x + timeInfo.w);

float Perlin3D( vec3 P ) {
	//return 0.5;
	//  https://github.com/BrianSharpe/Wombat/blob/master/Perlin3D.glsl

	// establish our grid cell and unit position
	vec3 Pi = floor(P);
	vec3 Pf = P - Pi;
	vec3 Pf_min1 = Pf - 1.0;

	// clamp the domain
	Pi.xyz = Pi.xyz - floor(Pi.xyz * ( 1.0 / 69.0 )) * 69.0;
	vec3 Pi_inc1 = step( Pi, vec3( 69.0 - 1.5 ) ) * ( Pi + 1.0 );

	// calculate the hash
	vec4 Pt = vec4( Pi.xy, Pi_inc1.xy ) + vec2( 50.0, 161.0 ).xyxy;
	Pt *= Pt;
	Pt = Pt.xzxz * Pt.yyww;
	const vec3 SOMELARGEFLOATS = vec3( 635.298681, 682.357502, 668.926525 );
	const vec3 ZINC = vec3( 48.500388, 65.294118, 63.934599 );
	vec3 lowz_mod = vec3( 1.0 / ( SOMELARGEFLOATS + Pi.zzz * ZINC ) );
	vec3 highz_mod = vec3( 1.0 / ( SOMELARGEFLOATS + Pi_inc1.zzz * ZINC ) );
	vec4 hashx0 = fract( Pt * lowz_mod.xxxx );
	vec4 hashx1 = fract( Pt * highz_mod.xxxx );
	vec4 hashy0 = fract( Pt * lowz_mod.yyyy );
	vec4 hashy1 = fract( Pt * highz_mod.yyyy );
	vec4 hashz0 = fract( Pt * lowz_mod.zzzz );
	vec4 hashz1 = fract( Pt * highz_mod.zzzz );

	// calculate the gradients
	vec4 grad_x0 = hashx0 - 0.49999;
	vec4 grad_y0 = hashy0 - 0.49999;
	vec4 grad_z0 = hashz0 - 0.49999;
	vec4 grad_x1 = hashx1 - 0.49999;
	vec4 grad_y1 = hashy1 - 0.49999;
	vec4 grad_z1 = hashz1 - 0.49999;
	vec4 grad_results_0 = inversesqrt( grad_x0 * grad_x0 + grad_y0 * grad_y0 + grad_z0 * grad_z0 ) * ( vec2( Pf.x, Pf_min1.x ).xyxy * grad_x0 + vec2( Pf.y, Pf_min1.y ).xxyy * grad_y0 + Pf.zzzz * grad_z0 );
	vec4 grad_results_1 = inversesqrt( grad_x1 * grad_x1 + grad_y1 * grad_y1 + grad_z1 * grad_z1 ) * ( vec2( Pf.x, Pf_min1.x ).xyxy * grad_x1 + vec2( Pf.y, Pf_min1.y ).xxyy * grad_y1 + Pf_min1.zzzz * grad_z1 );

	// Classic Perlin Interpolation
	vec3 blend = Pf * Pf * Pf * (Pf * (Pf * 6.0 - 15.0) + 10.0);
	vec4 res0 = mix( grad_results_0, grad_results_1, blend.z );
	vec4 blend2 = vec4( blend.xy, vec2( 1.0 - blend.xy ) );
	float final = dot( res0, blend2.zxzx * blend2.wwyy );
	return ( final * 1.1547005383792515290182975610039 );  // scale things to a strict -1.0->1.0 range  *= 1.0/sqrt(0.75)
}

float hash11(float p) {
	const float HASHSCALE1 = 0.1031;
	vec3 p3  = fract(vec3(p) * HASHSCALE1);
	p3 += dot(p3, p3.yzx + 19.19);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash31(float p) {
	const vec3 HASHSCALE3 = vec3(0.1031, 0.1030, 0.0973);
	vec3 p3 = fract(vec3(p) * HASHSCALE3);
	p3 += dot(p3, p3.yzx + 19.19);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

/***********************************************************************/
// Auxilary functions

vec2 GetWind(float period) {
	vec2 wind;
	wind = sin( vec2 (0, 1.56) + period * 5.0);
	//wind.x = sin(period * 5.0);
	//wind.y = cos(period * 5.0);
	return wind * 10.0f;
}

void DoWindVertexMove(inout vec4 mVP) {
	float simFrameFloor = floor(simFrame *  0.001333);
	float simFrameFract = fract(simFrame *  0.001333);
	vec2 curWind = GetWind(simFrameFloor);
	vec2 nextWind = GetWind(simFrameFloor + 1.0);
	float tweenFactor = smoothstep(0.0f, 1.0f, simFrameFract);
	vec2 wind = mix(curWind, nextWind, tweenFactor);

	#if 0
		// fractional part of model position, clamped to >.4
		vec3 modelXYZ = gl_ModelViewMatrix[3].xyz;
	#else
		vec3 modelXYZ = 16.0 * hash31(float(unitID));
	#endif
	modelXYZ = fract(modelXYZ);
	modelXYZ = clamp(modelXYZ, 0.4, 1.0);


	// crude measure of wind intensity
	float abswind = abs(wind.x) + abs(wind.y);

	vec4 cosVec;
	float simTime = 0.02 * simFrame;
	// these determine the speed of the wind"s "cosine" waves.
	cosVec.w = 0.0;
	cosVec.x = simTime * modelXYZ.x + mVP.x;
	cosVec.y = simTime * modelXYZ.z / 3.0 + modelXYZ.x;
	cosVec.z = simTime * 1.0 + mVP.z;

	// calculate "cosines" in parallel, using a smoothed triangle wave
	vec4 tri = abs(fract(cosVec + 0.5) * 2.0 - 1.0);
	cosVec = tri * tri *(3.0 - 2.0 * tri);

	float limit = clamp((mVP.x * mVP.z * mVP.y) / 3000.0, 0.0, 0.2);

	float diff = cosVec.x * limit;
	float diff2 = cosVec.y * clamp(mVP.y / 30.0, 0.05, 0.2);

	mVP.xyz += cosVec.z * limit * clamp(abswind, 1.2, 1.7);

	mVP.xz += diff + diff2 * wind;
	//mVP.y += float(UNITID/256);// + sin(simFrame *0.1)+15; // whoops this was meant as debug
}



// Recoil interpolates between two transforms per animated piece. Static pieces use the bind pose.
void GetModelSpaceVertex(in vec3 displacedPos, out vec4 msPosition, out vec3 msNormal, in vec3 safeTangent, out vec3 msTangent, in vec3 safeBitangent, out vec3 msBitangent)
{
	uint bID0 = pieceIndex;
	vec4 piecePos = vec4(displacedPos, 1.0);
	#ifdef STATICMODEL
		Transform tx = GetStaticPieceModelTransform(instData.w, bID0);
	#else
		Transform tx = SamplePose(instData.x + 2u * (bID0 + 1u));
	#endif

	msPosition = ApplyTransform(tx, piecePos);
	msNormal = RotateByQuaternion(tx.quat, normal);
	msTangent = RotateByQuaternion(tx.quat, safeTangent);
	msBitangent = RotateByQuaternion(tx.quat, safeBitangent);

	#if defined(USESKINNING) && !defined(STATICMODEL)
		vec4 weights;
		weights.x = float(GetUnpackedValue(bonesInfo.y, 0u)) / 255.0 * float(tx.trSc.w > 0.0);
		if (weights.x == 1.0)
			return;
		weights.yzw = vec3(
			float(GetUnpackedValue(bonesInfo.y, 1u)) / 255.0,
			float(GetUnpackedValue(bonesInfo.y, 2u)) / 255.0,
			float(GetUnpackedValue(bonesInfo.y, 3u)) / 255.0
		);

		float wSum = weights[0];
		msPosition *= weights[0];
		msNormal   *= weights[0];
		msTangent  *= weights[0];
		msBitangent*= weights[0];

		Transform bposeTra = transforms[instData.w + bID0];

		// Vertex[ModelSpace,BoneX] = PieceMat[BoneX] * InverseBindPosMat[BoneX] * BindPosMat[Bone0] * Vertex[Bone0]
		for (uint bi = 1; bi < 3; ++bi) {
			uint bID = GetUnpackedValue(bonesInfo.x, bi) + (GetUnpackedValue(bonesInfo.z, bi) << 8u);

			if (bID == 0xFFFFu || weights[bi] == 0.0)
				continue;

			Transform bposeInvTra = InvertTransformAffine(transforms[instData.w + bID]);
			Transform boneTx = SamplePose(instData.x + 2u * (bID + 1u));
			weights[bi] *= float(boneTx.trSc.w > 0.0);

			Transform skin = ApplyTransform(boneTx, ApplyTransform(bposeInvTra, bposeTra));
			msPosition  += ApplyTransform(skin, piecePos) * weights[bi];
			msNormal    += RotateByQuaternion(skin.quat, normal) * weights[bi];
			msTangent   += RotateByQuaternion(skin.quat, safeTangent) * weights[bi];
			msBitangent += RotateByQuaternion(skin.quat, safeBitangent) * weights[bi];
			wSum        += weights[bi];
		}

		if (wSum > 0.0) {
			msPosition  /= wSum;
			msNormal    /= wSum;
			msTangent   /= wSum;
			msBitangent /= wSum;
		}
	#endif
}

mat4 rotationMatrix(vec3 rot) {
	float c1 = cos(rot.x);
	float s1 = sin(rot.x);
	float c2 = cos(rot.y);
	float s2 = sin(rot.y);
	float c3 = cos(rot.z);
	float s3 = sin(rot.z);

	// Rotation matrices for each axis
	mat4 rx = mat4(1.0, 0.0, 0.0, 0.0,
				   0.0, c1, -s1, 0.0,
				   0.0, s1, c1, 0.0,
				   0.0, 0.0, 0.0, 1.0);

	mat4 ry = mat4(c2, 0.0, s2, 0.0,
				   0.0, 1.0, 0.0, 0.0,
				   -s2, 0.0, c2, 0.0,
				   0.0, 0.0, 0.0, 1.0);

	mat4 rz = mat4(c3, -s3, 0.0, 0.0,
				   s3, c3, 0.0, 0.0,
				   0.0, 0.0, 1.0, 0.0,
				   0.0, 0.0, 0.0, 1.0);

	// Combined rotation matrix, order is important
	return rz * ry * rx;
}


/***********************************************************************/
// Vertex shader main()

#line 12000
void main(void)
{
	#ifdef CUS_COPY_MESH
		vertices[gl_VertexID - packedBase] = MeshVertex(vec4(pos, 0), vec4(inputNormal, 0),
			vec4(T, 0), vec4(B, 0), uv, uvec4(bonesInfo, 0u));
		gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
		return;
	#endif
	#ifdef CUS_CAPTURE
		// Animated units must not hide stationary neighbors in a reusable
		// depth mask. A missing mask keeps every triangle for that instance.
		if (poseData[gl_InstanceID * poseStride].x != 0.0) {
			gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
			return;
		}
	#endif
	#ifdef CUS_MARK_VISIBLE
		visibilityInstance = gl_InstanceID;
	#endif

	#ifdef CUS_PACKED_MESH
		// The upper 16 bits select the original instance, the lower 16 its vertex.
		uint index = uint(gl_VertexID) & 65535u;
		int sourceIndex = packedBase + int(index);
		MeshVertex vertex = vertices[index];
		vec3 pos = vertex.position.xyz;
		normal = vertex.normal.xyz;
		vec3 T = vertex.tangent.xyz;
		vec3 B = vertex.bitangent.xyz;
		vec4 uv = vertex.uv;
		bonesInfo = vertex.bones.xyz;
		instData = instances[uint(gl_VertexID) >> 16u];
	#else
		int sourceIndex = gl_VertexID;
		normal = inputNormal;
	#endif
	bool missing = dot(normal, normal) < 1e-8;
	if (missing) {
		normal = sourceIndex < normalTable.length() ? unpackSnorm4x8(normalTable[sourceIndex]).xyz : vec3(0.0);
		if (dot(normal, normal) < 1e-8) normal = vec3(0.0, 1.0, 0.0);
	}
	unitID = int(UNITID);
	userDefined2 = UNITUNIFORMS.userDefined[2].rgb;
	vec4 piecePos = vec4(pos, 1.0);

	uvCoords = uv.xy;
	healthFraction = clamp(UNITUNIFORMS.health / max(UNITUNIFORMS.maxHealth, 0.0001), 0.0, 1.0);
	#ifdef CUS_CONSTRUCTION
		// Incomplete models have low health even when undamaged. Keep their geometry intact.
		float build = UNITUNIFORMS.userDefined[1].w;
		if (build > 0.5) healthFraction = 1.0;
	#endif

	#ifdef TREE_RANDOMIZATION
		float randomScale = fract(float(unitID)*0.01)*0.2 + 0.9;
		piecePos.xyz *= randomScale;
	#endif

	#if (XMAS == 1)
	//	piecePos.xyz +=  piecePos.xyz * 10.0 * UNITUNIFORMS.userDefined[2].y; // number 9
	#endif

	pieceVertexPosOrig = piecePos.xyz;
	vec3 modelVertexNormal = normal;

	%%VERTEX_PRE_TRANSFORM%%

	if (BITMASK_FIELD(bitOptions, OPTION_TREEWIND)) {
		DoWindVertexMove(piecePos);
	}

	#ifdef ENABLE_OPTION_HEALTH_DISPLACE
	if (BITMASK_FIELD(bitOptions, OPTION_HEALTH_DISPLACE)) {
		if (healthFraction < 0.95 || baseVertexDisplacement > 0.01){
			vec3 seedVec = 0.1 * piecePos.xyz;
			seedVec.y += 1024.0 * hash11(float(unitID));
			float damageAmount = (1.0 - healthFraction) * 0.8;
			piecePos.xyz +=
				max(damageAmount , baseVertexDisplacement) *
				vertexDisplacement *							//vertex displacement value
				Perlin3D(seedVec) * normalize(piecePos.xyz);

		}
	}
	#endif

	vec4 modelPos = vec4(pos, 1.0); // model-space position	

	//no need to do Gram-Schmidt re-orthogonalization, because engine does it for us anyway
	vec3 safeT = T; // already defined REM
	vec3 safeB = B; // already defined REM
	if (missing) {
		safeT = safeB = vec3(0.0);
	} else if (dot(safeT, safeT) < 0.1 || dot(safeB, safeB) < 0.1) {
		safeT = vec3(1.0, 0.0, 0.0);
		safeB = vec3(0.0, 0.0, 1.0);
	}

	vec3 modelSpaceTangent;
	vec3 modelSpaceBitangent;
	#ifdef CUS_CONSTANT_NORMAL
		// Rotation and skinning are linear. Transform the mapped normal in
		// place of the tangent so the bitangent rotation can be eliminated.
		vec3 mappedNormal = atlasNormal * 2.0 - 1.0;
		safeT = mat3(safeT, safeB, normal) * mappedNormal;
	#endif
	GetModelSpaceVertex(piecePos.xyz, modelPos, modelVertexNormal, safeT, modelSpaceTangent, safeB, modelSpaceBitangent);

	Transform modelToWorldTX = SamplePose(instData.x);
	vec4 worldPos = ApplyTransform(modelToWorldTX, modelPos);
	#ifdef CUS_CONSTRUCTION
		#ifdef CUS_BUILD_MSAA
			gl_ClipDistance[1] = 1.0;
		#endif
		buildParams = vec4(0.0);
		if (build > 0.5) {
			vec3 bounds = UNITUNIFORMS.userDefined[3].yzw;
			buildPos = modelPos.xyz;
			buildPos.y -= bounds.x;
			buildParams = vec4(floor(build), fract(build) * 2.0, bounds.yz);
			#ifdef CUS_BUILD_MSAA
				float t = buildParams.y;
				// Clip only above the highest possible point of each irregular front.
				float top = t * bounds.y;
				int mode = int(buildParams.x);
				if (mode == 1) top = (1.36 * t - 0.18 + 0.15) * bounds.y;
				if (mode == 2) top = (floor(t * 12.9) + 1.0) * (bounds.y / 11.0);
				if (mode == 3) top += t * 24.0;
				if (mode == 4) top += t * 14.0;
				if (mode == 5) top += t * 19.0;
				if (mode == 6) top = t * 1.22 * bounds.y;
				gl_ClipDistance[1] = t <= 0.0 ? -1.0 : (t >= 1.0 ? 1.0 : top - buildPos.y);
			#endif
		}
	#endif
	worldVertexPos = worldPos;
	worldNormal = RotateByQuaternion(modelToWorldTX.quat, modelVertexNormal);
	#ifdef CUS_CONSTANT_NORMAL
		lightingNormal = RotateByQuaternion(modelToWorldTX.quat, modelSpaceTangent);
	#else
		worldTangent = RotateByQuaternion(modelToWorldTX.quat, modelSpaceTangent);
		worldBitangent = RotateByQuaternion(modelToWorldTX.quat, modelSpaceBitangent);
	#endif

	#if (RENDERING_MODE != 2) //non-shadow pass

		%%VERTEX_UV_TRANSFORM%%

		#ifdef ENABLE_OPTION_TREADS
		if (BITMASK_FIELD(bitOptions, OPTION_TREADS_ARM) || BITMASK_FIELD(bitOptions, OPTION_TREADS_CORE) || BITMASK_FIELD(bitOptions, OPTION_TREADS_LEG)) {
			#define ATLAS_SIZE 4096.0
			#define PX_TO_UV(x) (float(x) / ATLAS_SIZE)
			#define IN_PIXEL_RECT(uv, left, top, width, height) (all(bvec4(	uv.x >= PX_TO_UV(left),         uv.y <= 1.f - PX_TO_UV(top),  uv.x <= PX_TO_UV(left + width), uv.y >= 1.f - PX_TO_UV(top + height) 	)))

			// apply a minimum amount of "speed" when not completely stopped
			// so that tracks appear to "spin up/down as they dig into the ground"
			// instead of jittering strangely at low speed
			float unitSpeed = uni[instData.y].speed.w;

			if (unitSpeed > 0.5) {
				unitSpeed = max(3, unitSpeed);
			}

			// unitSpeed gets multiplied by [0, 1, 2, 3, ..., loop end)
			// keep this low or else track animation will vary too much based on abritary frame count
			// applies a sort of "jitter" effect to the track UVs based on unit speed

			// it is a very poor estimation of "distance traveled"
			// but...
			// as long as the end result looks like the tracks are moving it is good enough for now

			float loopingFrameCount = mod(simFrame, 8.0); // Greatest Common Factor (12, 20, 56, ...) = 4
			float baseOffset = loopingFrameCount * unitSpeed;

			// ################# ARMADA ##################
			if (BITMASK_FIELD(bitOptions, OPTION_TREADS_ARM)) {
				const float texSpeedMult = 4.0;
				if (IN_PIXEL_RECT(uvCoords, 2573, 1548, 498, 82)) {
					// Arm small (top) width 12px
					uvCoords.x += PX_TO_UV(mod(baseOffset * texSpeedMult, 12.0));
				} else if (IN_PIXEL_RECT(uvCoords, 2572, 1631, 500, 132)) {
					// Arm big (bot) width 20px
					uvCoords.x += PX_TO_UV(mod(baseOffset * texSpeedMult, 20.0));
				}
			}

			// ################# CORTEX ##################
			if (BITMASK_FIELD(bitOptions, OPTION_TREADS_CORE)) {
				const float texSpeedMult = -6.0;
				const float texSpeedMult2 = 3.0;

				if (IN_PIXEL_RECT(uvCoords, 3042, 3839, (ATLAS_SIZE - 3042), (ATLAS_SIZE - 3839))) {
					// tracks are right up against the bottom right of the texture
					// Cor big (right bot) width 56px
					uvCoords.x += PX_TO_UV(mod(baseOffset * texSpeedMult, 56.0));
				} else if (IN_PIXEL_RECT(uvCoords, 192, 636, 511, 68)) {
					// Cor small (top) width 24px
					uvCoords.x += PX_TO_UV(mod(baseOffset * texSpeedMult2, 24.0));
				} else if (IN_PIXEL_RECT(uvCoords, 189, 705, 506, 94)) {
					// Cor small (bot) width 28px
					uvCoords.x += PX_TO_UV(mod(baseOffset * texSpeedMult2, 28.0));
				}
			}

			// ################# LEGION ##################
			if (BITMASK_FIELD(bitOptions, OPTION_TREADS_LEG)) {
				const float texSpeedMult = -6.0;

				if (IN_PIXEL_RECT(uvCoords, 2613, 768, 660, 404)) {
					// Legion Rubber and Steel tracks (top right) width 55px
					uvCoords.x += PX_TO_UV(mod(baseOffset * texSpeedMult, 55.0));
				}
			}

			#undef ATLAS_SIZE
			#undef IN_PIXEL_RECT
			#undef PIXELS_TO_UV
		}
		#endif

		// Pass the 11-bit palette index directly. Bits 11 and 12 carry the
		// local selection and hover flags, respectively.
		// Bit 13 flags reconstructed normals on two-sided pieces.
		paletteAndSelection = (instData.z & 0x07FFu) | (missing ? 0x2000u : 0u);
		#ifndef CUS_LIGHTS_ONLY
			selectionFacing = 0.0;
			float selection = UNITUNIFORMS.userDefined[1].z;
			if (selection > 0.25) {
				if (selection == 1.0 || selection == 3.0) {
					paletteAndSelection |= 0x0800u;
					selectionFacing = dot(worldNormal, normalize(cameraViewInv[3].xyz - worldPos.xyz));
				}
				if (selection > 1.5) paletteAndSelection |= 0x1000u;
			}
		#endif

		//if (BITMASK_FIELD(bitOptions, OPTION_SHADOWMAPPING)) {
			shadowVertexPos = shadowView * worldPos;
			//shadowVertexPos.xyz = shadowVertexPos.xyz / shadowVertexPos.w
			shadowVertexPos.xy += vec2(0.5);  //no need for shadowParams anymore
			//shadowVertexPos = shadowProj * shadowVertexPos;
		//}

		if (BITMASK_FIELD(bitOptions, OPTION_VERTEX_AO)) {
			//aoTerm = clamp(1.0 * fract(uv.x * 16384.0), shadowDensity.y, 1.0);
			aoTerm = clamp(1.0 * fract(uv.x * 16384.0), 0.1, 1.0);
		} else {
			aoTerm = 1.0;
		}

		if (BITMASK_FIELD(bitOptions, OPTION_FLASHLIGHTS)) {
			// modelMatrix[3][0] + modelMatrix[3][2] are Tx, Tz elements of translation of matrix
			selfIllumMod = max(-0.2, sin(simFrame * 2.0/30.0 + float(UNITID) * 0.1)) + 0.2;
		} else {
			selfIllumMod = 1.0;
		}

		if (BITMASK_FIELD(bitOptions, OPTION_MODELSFOG)) {
			vec4 ClipVertex = cameraView * worldVertexPos;
			// emulate linear fog
			float fogCoord = length(ClipVertex.xyz);
			fogFactor = (fogParams.y - fogCoord) * fogParams.w; // gl_Fog.scale == 1.0 / (gl_Fog.end - gl_Fog.start)
			fogFactor = clamp(fogFactor, 0.0, 1.0);
		}

		// are we drawing reflection pass, if yes, use reflection camera!
		if ((uint(drawPass) & 4u ) == 4u){
			gl_Position = reflectionViewProj * worldPos;
			// Dot world position against vec4(0,0,1,0), which will result in negative for underwater, discarding it
			gl_ClipDistance[0] = dot(worldPos, clipPlane0);
		}
		else{
			gl_Position = cameraViewProj * worldPos;
			#ifdef CUS_CAPTURE
				gl_Position.xy += sampleOffset * gl_Position.w;
				#ifdef CUS_MARK_VISIBLE
					// A pan can reveal the rest of a unit clipped at capture time.
					if (any(greaterThan(abs(gl_Position.xyz), vec3(gl_Position.w)))) {
						int stride = (triangleCount + 31) / 32 + 1;
						atomicOr(data[masksStart + (gl_InstanceID + 1) * stride - 1], 1u);
					}
				#endif
			#endif
			#if defined(CUS_CONSTRUCTION) && RENDERING_MODE == 0
				// Keep construction just ahead of Recoil's coplanar queue ghost.
				// The clip-space bias fades with distance down to a few depth steps.
				if (drawPass == 1 && build > 0.5)
					gl_Position.z -= 0.0015 + 2.4e-7 * gl_Position.w;
			#endif
			//gl_ClipDistance[0] = dot(worldPos, vec4(0.0, -1.0, 0.0, -1.0));
		}
		%%VERTEX_POST_TRANSFORM%%
	
	worldVertexPos.w = UNITUNIFORMS.userDefined[3].x; // cloakTime
	#elif (RENDERING_MODE == 2) //shadow pass

		vec4 lightVertexPos = shadowView * worldPos;
		vec3 lightVertexNormal = normal;

		float NdotL = clamp(dot(lightVertexNormal, vec3(0.0, 0.0, 1.0)), 0.0, 1.0);

		//use old bias formula from GetShadowPCFRandom(), but this time to write down shadow depth map values
		const float cb = 5e-5;
		float bias = cb * tan(acos(NdotL));
		bias = clamp(bias, 0.0, 5.0 * cb);

		lightVertexPos.xy += vec2(0.5);
		lightVertexPos.z += bias;

		gl_Position = shadowProj * lightVertexPos; //TODO figure out gl_ProjectionMatrix replacement ?
	#endif
}
