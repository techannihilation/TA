//shader version is added via gadget

#if (RENDERING_MODE == 2) //shadows pass. AMD requests that extensions are declared right on top of the shader
	#if (SUPPORT_DEPTH_LAYOUT == 1)
		//#extension GL_ARB_conservative_depth : enable // this is commented out because AMD wants me to add it at start of shader, hope this works...
		//#extension GL_EXT_conservative_depth : require
		// preserve early-z performance if possible
		// for future reference: https://github.com/buildaworldnet/IrrlichtBAW/wiki/Early-Fragment-Tests,-Hi-Z,-Depth,-Stencil-and-other-benchmarks
		#if (GL_ARB_conservative_depth == 1)
			layout(depth_unchanged) out float gl_FragDepth;
		#endif
	#endif
#endif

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
#define OPTION_PBROVERRIDE 12

#define OPTION_TREADS_LEG 13

%%GLOBAL_OPTIONS%%

/***********************************************************************/
// General definitions
#define BITMASK_FIELD(value, pos) ((uint(value) & (1u << uint(pos))) != 0u)

#define NORM2SNORM(value) (value * 2.0 - 1.0)
#define SNORM2NORM(value) (value * 0.5 + 0.5)


/***********************************************************************/
// Rendering & PBR definitions

#if (RENDERING_MODE == 1)
	#define GBUFFER_NORMTEX_IDX 0
	#define GBUFFER_DIFFTEX_IDX 1
	#define GBUFFER_SPECTEX_IDX 2
	#define GBUFFER_EMITTEX_IDX 3
	#define GBUFFER_MISCTEX_IDX 4

	#define GBUFFER_COUNT 5
#endif

#line 20270


/***********************************************************************/
// Sampler uniforms
uniform sampler2D texture1;			//0
#ifdef CUS_CONSTANT_NORMAL
	uniform vec3 atlasMaterial;
#endif
uniform sampler2D texture2;			//1
uniform sampler2D normalTex;		//2

uniform sampler2D texture1w;		//3
uniform sampler2D texture2w;		//4
uniform sampler2D normalTexw;		//5

uniform sampler2DShadow shadowTex;	//6
uniform samplerCube reflectTex;		//7

/***********************************************************************/


//uniform int shadowsQuality;
int shadowsQuality = 0;
uniform int materialIndex;

//uniform vec3 rndVec;

#ifdef USE_LOSMAP
	//uniform vec2 mapSize;
	//uniform float inLosMode;
	uniform sampler2D losMapTex;	//8
#endif


/***********************************************************************/
// PBR uniforms
uniform sampler2D brdfLUT;			//9
uniform sampler3D noisetex3dcube;			//10
uniform sampler2D envLUT;			//11




uniform float gamma = 1.0;


//[0]-healthMix, [1]-healthMod, [2]-vertDisplacement, [3]-tracks
//uniform float floatOptions[4];

uniform float baseVertexDisplacement = 0.0; // this is for the scavengers,
uniform int drawPass = 1;
/***********************************************************************/
// Options
const int bitOptions = CUS_MATERIAL_OPTIONS;

uniform float brightnessFactor = 1.5;
//int bitOptions = 1 +  2 + 8 + 16 + 128 + 256;

float simFrame = (timeInfo.z * 30.0);

float textureLODBias =  -0.5; //-0.5 * sin (simFrame * 0.1) - 0.5;

//uniform float pbrParams[8];

/*  Spring.GetConfigFloat("tonemapA", 4.75),
	Spring.GetConfigFloat("tonemapB", 0.75),
	Spring.GetConfigFloat("tonemapC", 3.5),
	Spring.GetConfigFloat("tonemapD", 0.85),
	Spring.GetConfigFloat("tonemapE", 1.0),
	Spring.GetConfigFloat("envAmbient", 0.25),
	Spring.GetConfigFloat("unitSunMult", 1.0),
	Spring.GetConfigFloat("unitExposureMult", 1.0),*/

//float pbrParams[8] = float[8](4.75, 0.75, 3.5, 0.85, 1.0, 0.25, 1.0, 1.0 );	// old pre gl4 cus values
float pbrParams[8] = float[8](4.85, 0.85, 3.5, 0.85, 1.0, 0.23, 0.6, 0.6 );

/***********************************************************************/
// Shadow mapping quality params
struct ShadowQuality {
	float samplingRandomness;	// 0.0 - blocky look, 1.0 - random points look
	float samplingDistance;		// how far shadow samples go (in shadowmap texels) as if it was applied to 8192x8192 sized shadow map
	int shadowSamples;			// number of shadowmap samples per fragment
};

#define SHADOW_QUALITY_PRESETS 4
const ShadowQuality shadowQualityPresets[SHADOW_QUALITY_PRESETS] = ShadowQuality[](
	ShadowQuality(0.0, 0.0, 1),	// hard
	ShadowQuality(1.0, 1.0, 3),	// soft
	ShadowQuality(0.4, 2.0, 6),	// softer
	ShadowQuality(0.4, 3.0, 8)	// softest
);


%%FRAGMENT_GLOBAL_NAMESPACE%%


/***********************************************************************/
// Varyings
in Data {
	vec3 pieceVertexPosOrig;
	vec4 worldVertexPos; //.w contains cloakTime
	// TBN matrix components
	vec3 worldNormal;
	#ifdef CUS_CONSTANT_NORMAL
		vec3 lightingNormal;
	#else
		vec3 worldTangent;
		vec3 worldBitangent;
	#endif

	vec2 uvCoords;
	flat uint paletteAndSelection;
	#ifdef CUS_CONSTRUCTION
		vec3 buildPos;
		flat vec4 buildParams;
	#endif
	float selectionFacing;

	// shadowPosition
	vec4 shadowVertexPos;


	//vec3 debugvarying; // for passing through debug garbage
	// auxilary varyings
	float aoTerm;
	float fogFactor;
	flat float selfIllumMod;
	flat float healthFraction;
	flat int unitID;
	flat vec3 userDefined2;
};


/***********************************************************************/
// Generic constants
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

const mat3 RGB2YCBCR = mat3(
	0.2126, -0.114572, 0.5,
	0.7152, -0.385428, -0.454153,
	0.0722, 0.5, -0.0458471);

const mat3 YCBCR2RGB = mat3(
	1.0, 1.0, 1.0,
	0.0, -0.187324, 1.8556,
	1.5748, -0.468124, -5.55112e-17);

//const float PI = acos(0.0) * 2.0;
const float PI = 3.1415926535897932384626433832795;

//const float goldenAngle = PI * (3.0 - sqrt(5.0));
const float goldenAngle = 2.3999632297286533222315555066336;

const float EPS = 1e-4;

/***********************************************************************/
// PBR constants
const float MIN_ROUGHNESS = 0.04;
const float DEFAULT_F0 = 0.04;

/***********************************************************************/
// Shadow mapping functions

// http://blog.marmakoide.org/?p=1
vec2 SpiralSNorm(int i, int N) {
	float theta = float(i) * goldenAngle;
	float r = sqrt(float(i)) / sqrt(float(N));
	return vec2 (r * cos(theta), r * sin(theta));
}

float hash12L(vec2 p) {
	const float HASHSCALE1 = 0.1031;
	vec3 p3  = fract(vec3(p.xyx) * HASHSCALE1);
	p3 += dot(p3, p3.yzx + 19.19);
	return fract((p3.x + p3.y) * p3.z);
}

// Derivatives of light-space depth with respect to texture2D coordinates
vec2 DepthGradient(vec3 xyz) {
	vec2 dZduv = vec2(0.0, 0.0);

	vec3 dUVZdx = dFdx(xyz);
	vec3 dUVZdy = dFdy(xyz);

	dZduv.x  = dUVZdy.y * dUVZdx.z;
	dZduv.x -= dUVZdx.y * dUVZdy.z;

	dZduv.y  = dUVZdx.x * dUVZdy.z;
	dZduv.y -= dUVZdy.x * dUVZdx.z;

	float det = (dUVZdx.x * dUVZdy.y) - (dUVZdx.y * dUVZdy.x);

	return dZduv / det;
}

float BiasedZ(float z0, vec2 dZduv, vec2 offset) {
	return z0 + dot(dZduv, offset);
}
#line 20600
float GetShadowPCFRandom(float NdotL) {
	float shadow = 0.0;

	vec3 shadowCoord = shadowVertexPos.xyz; // shadowVertexPos.w is always 1.0
	int presetIndex = clamp(shadowsQuality, 0, SHADOW_QUALITY_PRESETS - 1);

	float samplingRandomness = shadowQualityPresets[presetIndex].samplingRandomness;
	float samplingDistance = shadowQualityPresets[presetIndex].samplingDistance;
	int shadowSamples = 1;// shadowQualityPresets[presetIndex].shadowSamples;

	if (shadowSamples > 1) {
		/*
		vec2 dZduv = DepthGradient(shadowCoord.xyz);

		float rndRotAngle = NORM2SNORM(hash12L(gl_FragCoord.xy)) * PI / 2.0 * samplingRandomness;

		vec2 vSinCos = vec2(sin(rndRotAngle), cos(rndRotAngle));
		mat2 rotMat = mat2(vSinCos.y, -vSinCos.x, vSinCos.x, vSinCos.y);

		vec2 filterSize = vec2(samplingDistance / 8192.0);

		for (int i = 0; i < shadowSamples; ++i) {
			// SpiralSNorm return low discrepancy sampling vec2
			vec2 offset = (rotMat * SpiralSNorm( i, shadowSamples )) * filterSize;

			vec3 shadowSamplingCoord = vec3(shadowCoord.xy, 0.0) + vec3(offset, BiasedZ(shadowCoord.z, dZduv, offset));
			//vec3 shadowSamplingCoord = vec3(shadowCoord.xy, 0.0) + vec3(offset, shadowCoord.z);
			shadow += texture( shadowTex, shadowSamplingCoord ).r;
		}
		shadow /= float(shadowSamples);
		*/
	} else { //shadowSamples == 1
		float shadowTexelSizeInv = 0.5 / textureSize(shadowTex, 0).x; // Used to be hard coded as 0.00005
		float bias = shadowTexelSizeInv * tan(acos(NdotL));
		bias = clamp(bias, 0.0, 5.0 * shadowTexelSizeInv);
		shadowCoord.z -= bias;
		shadow = texture( shadowTex, shadowCoord ).r;

		// a neat trick i just learned
		//float dShadowX = dFdx(shadow);
		//float dShadowY = dFdy(shadow);
		//shadow = shadow + (abs(dShadowX) + abs(dShadowY))*0.5;

	}
	return shadow;
}


/***********************************************************************/
// Misc functions

float Perlin3D( vec3 P ) {

	return (textureLod(noisetex3dcube, fract(P*0.1), 0.0).a * 2.0 - 1.0);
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

ivec2 NPOT(ivec2 n) {
	ivec2 v = n;

	v--;
	v |= v >> 1;
	v |= v >> 2;
	v |= v >> 4;
	v |= v >> 8;
	v |= v >> 16;
	return ++v; // next power of 2
}

#define smoothclamp(v, v0, v1) ( mix(v0, v1, smoothstep(v0, v1, v)) )

/***********************************************************************/
// Spherical Harmonics Lib

// Constants, see here: http://en.wikipedia.org/wiki/Table_of_spherical_harmonics
#define k01 0.2820947918 // sqrt(  1/PI)/2
#define k02 0.4886025119 // sqrt(  3/PI)/2
#define k03 1.0925484306 // sqrt( 15/PI)/2
#define k04 0.3153915652 // sqrt(  5/PI)/4
#define k05 0.5462742153 // sqrt( 15/PI)/4
#define k06 0.5900435860 // sqrt( 70/PI)/8
#define k07 2.8906114210 // sqrt(105/PI)/2
#define k08 0.4570214810 // sqrt( 42/PI)/8
#define k09 0.3731763300 // sqrt(  7/PI)/4
#define k10 1.4453057110 // sqrt(105/PI)/4

// Y_l_m(s), where l is the band and m the range in [-l..l]
float SphericalHarmonic( in int l, in int m, in vec3 n )
{
	//----------------------------------------------------------
	if( l==0 )          return   k01;

	//----------------------------------------------------------
	if( l==1 && m==-1 ) return  -k02*n.y;
	if( l==1 && m== 0 ) return   k02*n.z;
	if( l==1 && m== 1 ) return  -k02*n.x;

	//----------------------------------------------------------
	if( l==2 && m==-2 ) return   k03*n.x*n.y;
	if( l==2 && m==-1 ) return  -k03*n.y*n.z;
	if( l==2 && m== 0 ) return   k04*(3.0*n.z*n.z-1.0);
	if( l==2 && m== 1 ) return  -k03*n.x*n.z;
	if( l==2 && m== 2 ) return   k05*(n.x*n.x-n.y*n.y);
	//----------------------------------------------------------

	return 0.0;
}

mat3 shEvaluate(vec3 n) {
	mat3 r;
	r[0][0] =  SphericalHarmonic(0,  0, n);
	r[0][1] = -SphericalHarmonic(1, -1, n);
	r[0][2] =  SphericalHarmonic(1,  0, n);
	r[1][0] = -SphericalHarmonic(1,  1, n);

	r[1][1] =  SphericalHarmonic(2, -2, n);
	r[1][2] = -SphericalHarmonic(2, -1, n);
	r[2][0] =  SphericalHarmonic(2,  0, n);
	r[2][1] = -SphericalHarmonic(2,  1, n);
	r[2][2] =  SphericalHarmonic(2,  2, n);
	return r;
}

// Recovers the value of a SH function in the direction dir.
float shUnproject(mat3 functionSh, vec3 dir)
{
	mat3 sh = shEvaluate(dir);
	return
		dot(functionSh[0], sh[0]) +
		dot(functionSh[1], sh[1]) +
		dot(functionSh[2], sh[2]);
}

const vec3 convCoeff = vec3(1.0, 2.0/3.0, 1.0/4.0);
mat3 shDiffuseConvolution(mat3 sh) {
	mat3 r = sh;

	r[0][0] *= convCoeff.x;

	r[0][1] *= convCoeff.y;
	r[0][2] *= convCoeff.y;
	r[1][0] *= convCoeff.y;

	r[1][1] *= convCoeff.z;
	r[1][2] *= convCoeff.z;
	r[2][0] *= convCoeff.z;
	r[2][1] *= convCoeff.z;
	r[2][2] *= convCoeff.z;

	return r;
}

vec3 shToColor(mat3 shR, mat3 shG, mat3 shB, vec3 rayDir) {
	vec3 rgbColor = vec3(
		shUnproject(shR, rayDir),
		shUnproject(shG, rayDir),
		shUnproject(shB, rayDir));

	// A "max" is usually recomended to avoid negative values (can happen with SH)
	rgbColor = max(vec3(0.0), vec3(rgbColor));
	return rgbColor;
}

/***********************************************************************/
// Tonemapping and helper functions

/***********************************************************************/
// Gamma Correction
vec3 LINEARtoSRGB(vec3 c) {
	if (gamma == 1.0)
		return c;

	float invGamma = 1.0 / gamma;
	return pow(c, vec3(invGamma));
}

vec3 SRGBtoLINEAR(vec3 c) {
	if (gamma == 1.0)
		return c;

	return pow(c, vec3(gamma));
}


vec3 FilmicTM(in vec3 x) {
	vec3 outColor = max(vec3(0.0), x - vec3(0.004));
	return (outColor * (6.2 * outColor + 0.5)) / (outColor * (6.2 * outColor + 1.7) + 0.06);
}

vec3 Reinhard(const vec3 x) {
	// Reinhard et al. 2002, "Photographic Tone Reproduction for Digital Images", Eq. 3
	return LINEARtoSRGB(x / (1.0 + dot(LUMA, x)));
}

vec3 JodieReinhard(vec3 c){
	float l = dot(c, LUMA);
	vec3 tc = c / (c + 1.0);

	return LINEARtoSRGB(mix(c / (l + 1.0), tc, tc));
}

vec3 ACESFilmicTM(in vec3 x) {
	float a = 2.51;
	float b = 0.03;
	float c = 2.43;
	float d = 0.59;
	float e = 0.14;
	return LINEARtoSRGB((x * (a * x + b)) / (x * (c * x + d) + e));
}

vec3 Unreal(const vec3 x) {
	// Unreal, Documentation: "Color Grading"
	// Adapted to be close to Tonemap_ACES, with similar range
	// Gamma 2.2 correction is baked in, don't use with sRGB conversion!
	return x / (x + 0.155) * 1.019;
}

vec3 ACESRec2020(const vec3 x) {
	// Narkowicz 2016, "HDR Display вЂ“ First Steps"
	const float a = 15.8;
	const float b = 2.12;
	const float c = 1.2;
	const float d = 5.92;
	const float e = 1.9;
	return LINEARtoSRGB((x * (a * x + b)) / (x * (c * x + d) + e));
}

vec3 CustomTM(const vec3 x) {
	return LINEARtoSRGB((x * (pbrParams[0] * x + pbrParams[1])) / (x * (pbrParams[2] * x + pbrParams[3]) + pbrParams[4]));
}

#ifndef TONEMAP
	#define TONEMAP(c) LINEARtoSRGB(c)
#endif

#ifdef SHIFT_RGBHSV
	vec3 rgb2hsv(vec3 c)
	{
		vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
		vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
		vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));

		float d = q.x - min(q.w, q.y);
		float e = 1.0e-10;
		return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
	}

	vec3 hsv2rgb(vec3 c)
	{
		vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
		vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
		return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
	}
#endif

/***********************************************************************/
// Environment sampling functions

#line 21000

#ifndef ENV_SMPL_NUM
	#define ENV_SMPL_NUM 64
#endif

#ifndef USE_ENVIRONMENT_DIFFUSE
	#define USE_ENVIRONMENT_DIFFUSE 1
#endif

#ifndef USE_ENVIRONMENT_SPECULAR
	#define USE_ENVIRONMENT_SPECULAR 1
#endif

#if (ENV_SMPL_NUM == 0)
	#undef USE_ENVIRONMENT_DIFFUSE
	#undef USE_ENVIRONMENT_SPECULAR
	#define USE_ENVIRONMENT_DIFFUSE 0
	#define USE_ENVIRONMENT_SPECULAR 0
#endif

#define FAKE_ENV_HDR 0.4
#define FAKE_ENV_THR 0.55
vec3 SampleReflectionMapMod(vec3 colorIn){
	vec3 color = SRGBtoLINEAR(colorIn);
	#if defined (FAKE_ENV_HDR)
		color *= 1.0 + FAKE_ENV_HDR * smoothstep(FAKE_ENV_THR, 1.0, dot(LUMA, color)); //HDR for poors
	#endif
	return color;
}

vec3 SampleReflectionMap(vec3 sp, float lodBias){
	return SampleReflectionMapMod(texture(reflectTex, sp, lodBias).rgb);
}

vec3 SampleReflectionMapLod(vec3 sp, float lodBias){
	return SampleReflectionMapMod(textureLod(reflectTex, sp, lodBias).rgb);
}

vec3 SampleEnvironmentWithRoughness(vec3 samplingVec, float roughness) {
	float maxLodLevel = log2(float(textureSize(reflectTex, 0).x));

	// makes roughness of reflection scale perceptually much more linear
	// Assumes "CubeTexSizeReflection" = 1024
	maxLodLevel -= 4.0;

	float lodBias = maxLodLevel * roughness;

	return SampleReflectionMap(samplingVec, lodBias);
}

vec3 SpherePoints_GoldenAngle(float i, float numSamples) {
	float theta = i * goldenAngle;
	float z = (1.0 - 1.0 / numSamples) * (1.0 - 2.0 * i / (numSamples - 1.0));
	float radius = sqrt(1.0 - z * z);
	return vec3(radius * vec2(cos(theta), sin(theta)), z);
}

void TextureEnvBlured(in vec3 N, in vec3 Rv, out vec3 iblDiffuse, out vec3 iblSpecular) {
	iblDiffuse = vec3(0.0);
	iblSpecular = vec3(0.0);

	vec2 sum = vec2(0.0);

	vec2 ts = vec2(textureSize(reflectTex, 0));
	float maxMipMap = log2(max(ts.x, ts.y));

	vec2 lodBias = vec2(maxMipMap - 4.0, 4.0);

	mat3 shR, shG, shB;

	#if 0 //loop version
		for (int x = 0; x < 3; ++x)
			for (int y = 0; y < 3; ++y) {
				vec3 lutsample = texelFetch(envLUT, ivec2(x, y), 0).rgb;
				shR[x][y] = lutsample.r;
				shG[x][y] = lutsample.g;
				shB[x][y] = lutsample.b;
			}
	#else //unrolled version
		#define SH_FILL(x, y) \
		{ \
			vec3 lutsample = texelFetch(envLUT, ivec2(x, y), 0).rgb; \
			shR[x][y] = lutsample.r; \
			shG[x][y] = lutsample.g; \
			shB[x][y] = lutsample.b; \
		}
		SH_FILL(0, 0)
		SH_FILL(0, 1)
		SH_FILL(0, 2)

		SH_FILL(1, 0)
		SH_FILL(1, 1)
		SH_FILL(1, 2)

		SH_FILL(2, 0)
		SH_FILL(2, 1)
		SH_FILL(2, 2)

		#undef SH_FILL
	#endif

	mat3 shRD = shDiffuseConvolution(shR);
	mat3 shGD = shDiffuseConvolution(shG);
	mat3 shBD = shDiffuseConvolution(shB);

	iblDiffuse = shToColor(shRD, shGD, shBD, N);
	iblSpecular = shToColor(shR, shG, shB, Rv);

	iblSpecular = mix(iblSpecular, SampleReflectionMapLod(Rv, 5.0), 0.1); //add some shininess
}


/***********************************************************************/
// PBR related functions

// Fresnel - Schlick
// F term
vec3 FresnelSchlick(vec3 R0, vec3 R90, float VdotH) {
	return R0 + (R90 - R0) * pow(clamp(1.0 - VdotH, 0.0, 1.0), 5.0);
}

// Fresnel - Schlick with Roughness - LearnOpenGL
vec3 FresnelSchlickWithRoughness(vec3 R0, vec3 R90, float VdotH, float roughness) {
	return R0 + (max(R90 - vec3(roughness), R0) - R0) * pow(1.0 - VdotH, 5.0);
}

// Fresnel - Blender - Seems like it's not applicable for us
vec3 FresnelBlenderWithRoughness(vec3 R0, vec3 R90, vec2 envBRDF) {
	return clamp(envBRDF.y * R90 + envBRDF.x * R0, vec3(0.0), vec3(1.0));
}
#define FresnelWithRoughness(R0, R90, VdotH, roughness, envBRDF) \
FresnelSchlickWithRoughness(R0, R90, VdotH, roughness)
//FresnelBlenderWithRoughness(R0, R90, envBRDF)

// Smith GGX Correlated visibility function
// Note: Vis = G / (4 * NdotL * NdotV)
#define VisibilityOcclusion(NdotL, NdotV, roughness2, roughness4) \
VisibilityOcclusionFast(NdotL, NdotV, roughness2)
//VisibilityOcclusionSlow(NdotL, NdotV, roughness4)

float VisibilityOcclusionFast(float NdotL, float NdotV, float roughness2) {
	float GGXV = NdotL * (NdotV * (1.0 - roughness2) + roughness2);
	float GGXL = NdotV * (NdotL * (1.0 - roughness2) + roughness2);

	float GGX = GGXV + GGXL;

	return mix(0.0, 0.5 / GGX, float(GGX > 0.0));
}

float VisibilityOcclusionSlow(float NdotL, float NdotV, float roughness4) {
	float GGXV = NdotL * sqrt(NdotV * NdotV * (1.0 - roughness4) + roughness4);
	float GGXL = NdotV * sqrt(NdotL * NdotL * (1.0 - roughness4) + roughness4);

	float GGX = GGXV + GGXL;

	return mix(0.0, 0.5 / GGX, float(GGX > 0.0));
}


float MicrofacetDistribution(float NdotH, float roughness4) {
	float f = (NdotH * roughness4 - NdotH) * NdotH + 1.0;
	return roughness4 / (/*PI */ f * f);
}

float ComputeSpecularAOFilament(float NoV, float diffuseAO, float roughness2) {
#if defined(SPECULAR_AO)
	return clamp(pow(NoV + diffuseAO, exp2(-16.0 * roughness2 - 1.0)) - 1.0 + diffuseAO, 0.0, 1.0);
#else
	return diffuseAO;
#endif
}

float AdjustRoughnessByNormalMap(in float roughness, in vec3 normal) {
	// Based on The Order : 1886 SIGGRAPH course notes implementation (page 21 notes)
	float nlen2 = dot(normal, normal);
	if (nlen2 < 1.0) {
		float nlen = sqrt(nlen2);
		float kappa = (3.0 * nlen -  nlen2 * nlen) / (1.0 - nlen2);
		// http://www.frostbite.com/2014/11/moving-frostbite-to-pbr/
		// page 91 : they use 0.5/kappa instead
		return min(1.0, sqrt(roughness * roughness + 1.0 / kappa));
	}
	return roughness;
}

/***********************************************************************/
// Rendering related functions
// // RNM - Already unpacked https://www.shadertoy.com/view/4t2SzR
vec3 NormalBlendUnpackedRNM(vec3 n1, vec3 n2) {
	n1 += vec3(0.0, 0.0, 1.0);
	n2 *= vec3(-1.0, -1.0, 1.0);

	return n1 * dot(n1, n2) / n1.z - n2;
}

/***********************************************************************/
// Shader output definitions
#if (RENDERING_MODE == 1)
	out vec4 fragData[GBUFFER_COUNT];
#else
	out vec4 fragData[1];
#endif

/***********************************************************************/


#ifdef CUS_CONSTRUCTION
float buildNoise(vec3 v) {
	v = fract(v * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

vec2 buildHex(vec2 p) {
	const vec2 size = vec2(1.0, 1.73205);
	vec2 a = mod(p, size) - size * 0.5;
	vec2 b = mod(p - size * 0.5, size) - size * 0.5;
	return dot(a, a) < dot(b, b) ? a : b;
}

// Keep the signed distance to the build front until coverage is resolved.
// A negative fourth component skips colouring on the finished surface.
vec4 buildField(int mode, vec3 localPos, vec3 buildNormal) {
	float t = buildParams.y;

	float height = buildParams.z;
	float radius = buildParams.w;
	float y = localPos.y / height;
	if (mode > 6) {
		// Subpixel details collapse into a simple faction-coloured band.
		float d = t - y;
		return vec4(d, 0.0, 0.0, d < 0.24 ? 0.0 : -1.0);
	}

	float d = t * height - localPos.y;
	if (mode == 3) { // TLL forge
		d += t * 24.0;
		if (d < 0.0 || d > 224.0) return vec4(d, 0.0, 0.0, -1.0);
		float seed = buildNoise(floor(localPos / vec3(7.0, 5.0, 7.0)));
		float rise = buildNoise(floor(localPos / vec3(16.0, 21.0, 16.0)));
		d -= 8.0 * seed + 16.0 * rise;
		return vec4(d, seed, rise, 0.0);
	}
	if (mode == 4) { // TALON nano
		d += t * 14.0;
		if (d < 0.0 || d > 126.0) return vec4(d, 0.0, 0.0, -1.0);
		float seed = buildNoise(floor(localPos * 0.4));
		d -= 14.0 * seed;
		return vec4(d, seed, 0.0, 0.0);
	}

	vec3 n = abs(buildNormal);
	vec2 side = vec2(n.x > n.z ? localPos.z : localPos.x, localPos.y);
	vec2 face = n.y > max(n.x, n.z) ? localPos.xz : side;
	if (mode == 1) { // ARM blueprint
		// Evaluate derivatives before neighbouring pixels cross the build plane.
		vec2 uv = face * (2.0 / BUILD_GRID_SIZE);
		vec2 delta = abs(fract(uv - 0.5) - 0.5) / max(fwidth(uv), vec2(0.0001));
		return vec4(d, delta, d < 74.0 ? 0.0 : -1.0);
	}
	if (mode == 2) { // CORE interlocking armour plates
		float row = floor(y * 11.0);
		d = t * 12.9 - row;
		if (d < 0.0 || d > 5.7) return vec4(d, 0.0, 0.0, -1.0);
		vec2 uv = vec2(side.x / radius * 4.4 + 0.5 * mod(row, 2.0), y * 11.0);
		float order = buildNoise(vec3(floor(uv), sign(localPos.x + localPos.z)));
		d -= order * 1.8;
		return vec4(d, fract(uv), order);
	}
	if (mode == 5) { // GOK hex plates
		d += t * 19.0;
		if (d < 0.0 || d > 77.0) return vec4(d, 0.0, 0.0, -1.0);
		vec2 coord = face / 17.0;
		vec2 cell = buildHex(coord);
		float seed = buildNoise(vec3(floor((coord - cell) * 4.0 + 0.01), 0.0));
		d -= 19.0 * seed;
		return vec4(d, cell, seed);
	}
	// RUMAD amber crystal facets
	d = t * 1.22 - y;
	if (d < 0.0 || d > 0.53) return vec4(d, 0.0, 0.0, -1.0);
	vec2 q = face / radius * vec2(6.7, 3.8);
	q.x += q.y * 0.48;
	vec2 f = fract(q);
	float mineral = buildNoise(vec3(floor(q), step(1.0, f.x + f.y)));
	float peak = abs(fract(side.x / radius * 5.2) - 0.5) * 2.0;
	d -= 0.12 * peak + 0.098 * mineral;
	return vec4(d, f, mineral);
}

vec4 buildSurface(int mode, out vec3 buildNormal) {
	buildNormal = worldNormal;
	float t = buildParams.y;
	if (t <= 0.0) discard;
	if (t >= 1.0) return vec4(1.0, 0.0, 0.0, -1.0);
	// Some S3O meshes have zero vertex normals. Recover the face direction
	// before discarding fragments, once for both projection and rim lighting.
	if (mode <= 6 && mode != 3 && mode != 4) {
		vec3 face = cross(dFdx(worldVertexPos.xyz), dFdy(worldVertexPos.xyz));
		if (dot(buildNormal, buildNormal) < 1e-8) buildNormal = face;
		buildNormal *= inversesqrt(max(dot(buildNormal, buildNormal), 1e-20));
	}
	vec4 surface = buildField(mode, buildPos, buildNormal);
#ifdef CUS_BUILD_MSAA
	// A clipped triangle may cover samples even when its centre is hidden.
	if (mode == 1) {
		surface.x = max(0.0, surface.x);
		return surface;
	}
	// Distant models have a planar front. Test only its one-pixel edge.
	if (mode > 6) {
		float d = surface.x;
		if (gl_NumSamples > 1 && abs(d) <= 0.5 * fwidth(d)) {
			float cut = t * buildParams.z;
			int mask = 0;
			for (int i = 0; i < gl_NumSamples; ++i) {
				if (interpolateAtSample(buildPos, i).y <= cut) mask |= 1 << i;
			}
			if (mask == 0) discard;
			gl_SampleMask[0] = mask;
			surface.x = max(0.0, d);
		}
		if (surface.x < 0.0) discard;
		return surface;
	}

	// Only the irregular band can mix hidden and visible samples.
	// Below it even the latest tile is complete. Include half a pixel
	// so sloped faces and cell boundaries cannot lose a covered sample.
	float h = buildParams.z;
	float low;
	if (mode == 2) low = (floor(t * 12.9 - 1.8) + 1.0) * (h / 11.0);
	else if (mode == 3) low = t * (h + 24.0) - 24.0;
	else if (mode == 4) low = t * (h + 14.0) - 14.0;
	else if (mode == 5) low = t * (h + 19.0) - 19.0;
	else low = (t * 1.22 - 0.218) * h;
	float upper = buildPos.y + 0.5 * fwidth(buildPos.y);
	if (gl_NumSamples > 1 && upper >= low) {
		// Evaluate just coverage at real sample positions. Material and
		// lighting still run once, including on partially covered pixels.
		int mask = 0;
		for (int i = 0; i < gl_NumSamples; ++i) {
			vec4 part = buildField(mode, interpolateAtSample(buildPos, i), buildNormal);
			if (part.x >= 0.0) {
				mask |= 1 << i;
				if (surface.x < 0.0) surface = part;
			}
		}
		if (mask == 0) discard;
		gl_SampleMask[0] = mask;
	}
#endif
	if (surface.x < 0.0) discard;
	return surface;
}

#if RENDERING_MODE != 2 && !defined(CUS_LIGHTS_ONLY)
vec3 buildColor(int mode, vec4 surface, vec3 base, vec3 V, vec3 buildNormal) {
	const vec3 distantTint[6] = vec3[6](
		vec3(0.10, 0.59, 1.0), vec3(1.0, 0.19, 0.028), vec3(1.0, 0.42, 0.04),
		vec3(0.15, 0.96, 0.20), vec3(0.60, 0.32, 1.0), vec3(0.98, 0.285, 0.025)
	);
	float d = surface.x;
	vec2 uv = surface.yz;
	float seed = surface.w;
	float t = buildParams.y;
	vec3 color;
	if (mode > 6) {
		color = mix(base, distantTint[mode - 7], 1.0 - smoothstep(0.0, 0.24, d));
	} else if (mode == 3) {
		float heat = exp2(-d * 0.060);
		color = mix(base, vec3(0.21, 0.034, 0.004), min(1.0, heat * 1.8));
		color += vec3(1.0, 0.26, 0.012) * heat * (1.0 + uv.x * 0.65);
		color += vec3(1.0, 0.85, 0.32) * exp2(-d * 0.245) * (1.0 + uv.y);
		float coal = buildNoise(floor(buildPos * 0.45));
		color += vec3(1.0, 0.69, 0.2) * step(0.89, coal) * exp2(-d * 0.038);
	} else if (mode == 4) {
		float heat = exp2(-d * 0.078);
		vec3 nano = mix(vec3(0.02, 0.86, 0.27), vec3(0.45, 1.0, 0.035), uv.x);
		color = mix(base, base * 0.39 + vec3(0.008, 0.20, 0.057), heat);
		color += nano * (heat * (0.15 + 0.91 * step(0.61, uv.x)) + exp2(-d * 0.22) * 0.43);
		color += vec3(0.6, 1.0, 0.39) * step(0.91, uv.x) * exp2(-d * 0.07);
	} else {
		float rim = 1.0 - abs(dot(buildNormal, V));
		if (mode == 1) {
			float grid = 1.0 - smoothstep(0.1, 1.0, min(uv.x, uv.y));
			float hatch = 0.5 + 0.5 * cos(buildPos.y * 1.35 - t * 50.0);
			vec3 blueprint = vec3(0.004, 0.042, 0.19) + base * 0.14;
			blueprint += vec3(0.1, 0.59, 1.0) * (0.65 * grid + 0.17 * hatch + 0.92 * rim * rim);
			color = mix(blueprint, base, smoothstep(29.0, 74.0, d));
			color += vec3(0.14, 0.72, 1.4) * exp2(-d * 0.2);
			color += vec3(0.96, 1.0, 1.0) * (1.0 - smoothstep(0.0, 2.8, d));
			color += vec3(0.03, 0.38, 1.0) * exp2(-abs(54.0 - d) * 0.6);
		} else if (mode == 2) {
			vec2 edge = min(uv, 1.0 - uv);
			float weld = 1.0 - smoothstep(0.018, 0.075, min(edge.x, edge.y * 0.70));
			float bars = step(0.51, fract(uv.x * 4.0 + uv.y * 0.95)) * step(0.62, uv.y) * step(uv.y, 0.94);
			float rivet = 1.0 - smoothstep(0.018, 0.05, length((edge - vec2(0.105, 0.18)) * vec2(1.0, 0.55)));
			vec3 steel = vec3(0.19, 0.012, 0.008) + 0.17 * base + vec3(0.39, 0.023, 0.003) * (0.30 + 0.7 * seed);
			steel *= 1.0 - bars * 0.80;
			steel += vec3(1.0, 0.19, 0.028) * (weld + rim * 0.27);
			steel += vec3(1.0, 0.69, 0.16) * (rivet + (1.0 - smoothstep(0.0, 0.125, d)) * 0.92);
			color = mix(steel, base, smoothstep(1.0, 2.77, d));
			color += vec3(0.72, 0.054, 0.003) * exp2(-abs(d - 2.28) * 5.0);
		} else if (mode == 5) {
			float border = max(abs(uv.x), dot(abs(uv), vec2(0.5, 0.866025)));
			vec3 plates = vec3(0.045, 0.018, 0.13) + base * 0.26 + vec3(0.32, 0.08, 0.54) * seed;
			plates += vec3(0.6, 0.32, 1.0) * (smoothstep(0.41, 0.498, border) + 0.8 * rim * rim);
			color = mix(plates, base, smoothstep(3.0, 58.0, d));
			color += vec3(0.84, 0.6, 1.2) * exp2(-d * 0.15);
		} else {
			vec2 edge = min(uv, 1.0 - uv);
			float facet = min(min(edge.x, edge.y), abs(uv.x + uv.y - 1.0) * 0.7);
			float gleam = pow(0.5 + 0.5 * sin(6.28 * seed + 22.0 * t), 7.0);
			vec3 crystal = mix(vec3(0.112, 0.036, 0.009), vec3(0.98, 0.285, 0.025), seed * seed) + base * 0.11;
			crystal += vec3(0.93, 0.315, 0.054) * (gleam * 0.58 + rim * rim * 0.59 + exp2(-facet * 49.0) * 0.61);
			color = mix(crystal, base, smoothstep(0.09, 0.31, d));
			color += vec3(1.0, 0.53, 0.145) * exp2(-d * 29.0);
		}
	}
	float fade = (mode == 2 || mode == 6) ? 0.935 : 0.955;
	return mix(color, base, smoothstep(fade, 1.0, t));
}
#endif
#endif

#if (RENDERING_MODE != 2) //non-shadow pass
// Fragment shader main()
void main(void){
	#line 30540

	#ifdef CUS_CONSTRUCTION
		#ifdef CUS_BUILD_MSAA
			// Completed models can share this program with nanoframes.
			gl_SampleMask[0] = -1;
		#endif
		int buildMode = int(buildParams.x);
		vec4 surface = vec4(-1.0);
		vec3 buildNormal;
		if (buildMode != 0) surface = buildSurface(buildMode, buildNormal);
	#endif

	vec2 myUV = uvCoords;

	// N - worldFragNormal
	vec3 N;

	#ifndef CUS_CONSTANT_NORMAL
	vec4 normalTexVal;
	if (BITMASK_FIELD(bitOptions, OPTION_NORMALMAPPING) || BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXRAPTORS)) {
		normalTexVal = texture(normalTex, myUV);
	}

	float healthMix;
	vec3 seedVec;

	#ifdef ENABLE_OPTION_HEALTH_TEXTURING
	vec4 myPerlin = vec4(0.0);
	if (BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXTURING) || BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXRAPTORS)) {
		seedVec = pieceVertexPosOrig.xyz * 0.6;
		seedVec.y += 1024.0 * hash11(float(unitID)) + dot(seedVec.xz, vec2(0.1,0.1));
		myPerlin = textureLod(noisetex3dcube, fract(seedVec.xyz*0.1), 0.0) * 2.0 - 1.0;
		
		healthMix = SNORM2NORM(myPerlin.x) * (2.0 - baseVertexDisplacement);
		healthMix = smoothstep(0.0, healthMix, max((1.0 - healthFraction) + baseVertexDisplacement, 0.0)) * 0.8; // Reduce maximum damage shading to 80%
	}
	#endif

	vec3 tbnNormal;
	vec3 wrecknormal;
	if (BITMASK_FIELD(bitOptions, OPTION_NORMALMAPPING)) {
		tbnNormal = NORM2SNORM(normalTexVal.xyz);

		#ifdef ENABLE_OPTION_HEALTH_TEXTURING
			if (BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXTURING) || BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXRAPTORS)) {
				if (healthMix > 0.05){
					vec3 tbnNormalw = NORM2SNORM(texture(normalTexw, myUV, textureLODBias).xyz);
					wrecknormal = tbnNormalw;
					tbnNormal = mix(tbnNormal, tbnNormalw, healthMix);
				}
			}
		#endif

		tbnNormal = normalize(tbnNormal);
	} else {
		tbnNormal = vec3(0.0, 0.0, 1.0);
	}
	#else
		const vec3 tbnNormal = vec3(0.0, 0.0, 1.0);
	#endif

	vec4 texColor1 = texture(texture1, myUV, textureLODBias);
	#ifdef CUS_CONSTANT_NORMAL
		vec4 texColor2 = vec4(atlasMaterial, 1.0);
	#else
		vec4 texColor2 = texture(texture2, myUV, textureLODBias);
	#endif

	#ifdef SHIFT_RGBHSV
		if (BITMASK_FIELD(bitOptions, OPTION_SHIFT_RGBHSV)){
			vec3 hsvColor1 = rgb2hsv(texColor1.rgb) + userDefined2.rgb;
			hsvColor1.r = fract(hsvColor1.r);
			//hsvColor1.gb = clamp(hsvColor1.gb, 0.0, 1.0);
			texColor1.rgb = hsv2rgb(hsvColor1);
		}
	#endif

	#ifdef TREE_RANDOMIZATION
		float funitID = float(unitID);
		vec3 randluma = (funitID * vec3(0.01,0.013, 0.017) - 0.5);
		float saturation =  clamp(dot(abs(texColor1.rgb - texColor1.gbr), vec3( 1.0)), 0.0, 1.0);
		randluma = fract(randluma)*( saturation) + 1.0;
		texColor1.rgb *= randluma;
	#endif

	#if defined(ENABLE_OPTION_HEALTH_TEXTURING) && !defined(CUS_CONSTANT_NORMAL)
		#if (RENDERING_MODE == 0)
		// disable this in deferred mode

			if (BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXTURING)) {
				if (healthMix > 0.05){
					vec4 texColor1w = texture(texture1w, myUV);
					vec4 texColor2w = texture(texture2w, myUV);
					healthMix *= (1.0 - 0.9 * texColor2.r); //emissive parts don't get too damaged
					texColor1 = mix(texColor1, texColor1w, healthMix);
					texColor2.xyz = mix(texColor2.xyz, texColor2w.xyz, healthMix);
					texColor2.z += 0.5 * healthMix; //additional roughness
				}
			}

		#endif
	#endif

	#ifdef LUMAMULT
	{
		vec3 yCbCr = RGB2YCBCR * texColor1.rgb;
		yCbCr.x = clamp(yCbCr.x * LUMAMULT, 0.0, 1.0);
		texColor1.rgb = YCBCR2RGB * yCbCr;
	}
	#endif
	vec4 teamCol = teamColor[paletteAndSelection & 0x07FFu];
	vec3 albedoColor = SRGBtoLINEAR(mix(texColor1.rgb, teamCol.rgb, texColor1.a));

	#ifndef CUS_CONSTANT_NORMAL
	if (BITMASK_FIELD(bitOptions, OPTION_HEALTH_TEXRAPTORS)) {
		float texHeight = normalTexVal.a;
		float healthyness = clamp(healthMix * 2.0 - 0.5, 0.0, 1.0); //healthyness of 0 is near dead, 1 is fully healthy
		if (texHeight < healthyness){
			float bloodRedDeepness = clamp((healthyness - texHeight) * 8.0, 0.0, 1.0);
			tbnNormal = mix(tbnNormal, vec3(0.0, 0.0, 1.0), bloodRedDeepness); // make the surface flat
			texColor2.g = 0.2;  // a bit metallic
			texColor2.b = texColor2.b * 0.2;  // completely polished
			albedoColor.rgb = mix(vec3(0.4, 0.0, 0.01), vec3(0.12, 0.0, 0.0), bloodRedDeepness);
		}
	}
		mat3 worldTBN = mat3(worldTangent, worldBitangent, worldNormal);
		N = normalize(worldTBN * tbnNormal);
	#else
		N = normalize(lightingNormal);
	#endif

	float emissiveness = texColor2.r;

	emissiveness = clamp(selfIllumMod * emissiveness, 0.0, 1.0);

	#ifdef METALNESS
		float metalness = METALNESS;
	#else
		float metalness = texColor2.g;
	#endif

	//metalness = SNORM2NORM( sin(simFrame * 0.05) );
	//metalness = 1.0;

	metalness = clamp(metalness, 0.0, 1.0);

	#ifdef ROUGHNESS
		float roughness = ROUGHNESS;
	#else
		float roughness = texColor2.b;
	#endif

	if (BITMASK_FIELD(bitOptions, OPTION_PBROVERRIDE)){
		emissiveness = 0.2;
		roughness = 0.8;
		metalness = 0.1;
	}

	//roughness = SNORM2NORM( sin(simFrame * 0.25) );
	//roughness = 0.5;

	// this is great to remove specular aliasing on the edges.
	#ifdef ROUGHNESS_AA
		roughness = mix(roughness, AdjustRoughnessByNormalMap(roughness, tbnNormal), ROUGHNESS_AA);
	#endif

	roughness = clamp(roughness, MIN_ROUGHNESS, 1.0);

	float roughness2 = roughness * roughness;
	float roughness4 = roughness2 * roughness2;

	// L - worldLightDir
	/// Sun light is considered infinitely far, so it stays same no matter worldVertexPos.xyz
	vec3 L = normalize(sunDir.xyz); //from fragment to light, world space

	#if defined(CUS_CONSTANT_NORMAL) && (RENDERING_MODE == 0 || defined(CUS_LIGHTS_ONLY)) && !defined(REFLECT_DISCARD)
		// In the main perspective pass each pixel defines a view ray. Its
		// eye-space Z is -1, so dividing by reciprocal clip W recovers height.
		// This lets the linker drop the full world position for ordinary units.
		vec2 ndc = 2.0 * (gl_FragCoord.xy - viewGeometry.zw) / viewGeometry.xy - 1.0;
		vec3 ray = mat3(cameraViewInv) * (cameraProjInv * vec4(ndc, 0.0, 1.0)).xyz;
		vec3 V = normalize(-ray);
		float selectionHeight = cameraViewInv[3].y + ray.y / gl_FragCoord.w;
	#else
		vec3 V = normalize(cameraViewInv[3].xyz - worldVertexPos.xyz);
		float selectionHeight = worldVertexPos.y;
	#endif

	// H - worldHalfVec
	vec3 H = normalize(L + V); //half vector

	// R - reflection of worldCameraDir against worldFragNormal
	vec3 Rv = -reflect(V, N);

	// dot products
	float NdotLu = dot(N, L);
	float NdotL = clamp(NdotLu, 0.0, 1.0);
	float NdotH = clamp(dot(H, N), 0.0, 1.0);
	float NdotV = clamp(dot(N, V), EPS, 1.0);
	float VdotH = clamp(dot(V, H), 0.0, 1.0);


	#if defined(ROUGHNESS_PERTURB_COLOR)
		float colorPerturbScale = mix(0.0, ROUGHNESS_PERTURB_COLOR, roughness);
		albedoColor *= (1.0 + colorPerturbScale * rndValue); //try cheap way first (no RGB2YCBCR / YCBCR2RGB)
	#endif


	/// shadows
	float shadowMult;
	float gShadow = 1.0; // shadow mapping
	float nShadow = smoothstep(0.0, 0.35, NdotLu); //normal based shadowing, always on

	{
		if (BITMASK_FIELD(bitOptions, OPTION_SHADOWMAPPING)) {
			gShadow = GetShadowPCFRandom(NdotL);
		}
		shadowMult = mix(1.0, min(nShadow, gShadow), shadowDensity.y);
	}

	///
	// calculate reflectance at normal incidence; if dia-electric (like plastic) use F0
	// of 0.04 and if it's a metal, use the albedo color as F0 (metallic workflow)
	vec3 F0 = vec3(DEFAULT_F0);
	vec3 F90;
	{
		F0 = mix(F0, albedoColor, metalness);

		float reflectance = max(F0.r, max(F0.g, F0.b));

		// Anything less than 2% is physically impossible and is instead considered to be shadowing. Compare to "Real-Time-Rendering" 4th editon on page 325.
		F90 = vec3(clamp(reflectance * 50.0, 0.0, 1.0));
	}

	vec2 envBRDF = textureLod(brdfLUT, vec2(NdotV, roughness), 0.0).rg;

	vec3 energyCompensation = clamp(1.0 + F0 * (1.0 / max(envBRDF.x, EPS) - 1.0), vec3(1.0), vec3(2.0));


	//// Direct (sun) PBR lighting
	vec3 dirContrib = vec3(0.0);
	vec3 outSpecularColor = vec3(0.0);

	if (any( greaterThan(vec2(NdotL, NdotV), vec2(EPS)) )) {
		// Cook-Torrance BRDF

		vec3 F = FresnelSchlick(F0, F90, VdotH);
		float Vis = VisibilityOcclusion(NdotL, NdotV, roughness2, roughness4);
		float D = MicrofacetDistribution(NdotH, roughness4);
		outSpecularColor = F * Vis * D /* * PI */;

		vec3 maxSun = mix(sunSpecularModel.rgb, sunDiffuseModel.rgb, step(dot(sunSpecularModel.rgb, LUMA), dot(sunDiffuseModel.rgb, LUMA)));
		#ifdef SUNMULT
			maxSun *= SUNMULT;
		#endif

		outSpecularColor *= maxSun;
		outSpecularColor *= NdotL * shadowMult;

		// Scale the specular lobe to account for multiscattering
		// https://google.github.io/filament/Filament.md.html#toc4.7.2
		outSpecularColor *= energyCompensation;

		 // kS is equal to Fresnel
		//vec3 kS = F;

		// for energy conservation, the diffuse and specular light can't
		// be above 1.0 (unless the surface emits light); to preserve this
		// relationship the diffuse component (kD) should equal 1.0 - kS.
		vec3 kD = vec3(1.0) - F;

		// multiply kD by the inverse metalness such that only non-metals
		// have diffuse lighting, or a linear blend if partly metal (pure metals
		// have no diffuse light).
		kD *= 1.0 - metalness;

		// add to outgoing radiance dirContrib
		dirContrib  = maxSun * (kD * albedoColor /* PI */) * NdotL * shadowMult;
		dirContrib += outSpecularColor;
	}

	#ifdef CUS_LIGHTS_ONLY
		// deferredLights.frag reads depth, normals and specular. Deferred
		// reflections are zero, so the direct specular term is complete.
		// Stop here to drop AO, selection, ambient and emissive work.
		float coverage = step(0.5, texColor2.a);
		fragData[GBUFFER_NORMTEX_IDX] = vec4(SNORM2NORM(N), coverage);
		fragData[GBUFFER_SPECTEX_IDX] = vec4(TONEMAP(outSpecularColor * EXPOSURE), coverage);
		fragData[GBUFFER_DIFFTEX_IDX] = vec4(0.0);
		fragData[GBUFFER_EMITTEX_IDX] = vec4(0.0);
		fragData[GBUFFER_MISCTEX_IDX] = vec4(0.0);
	#else

	// getSpecularDominantDirection (Filament)
	Rv = mix(Rv, N, roughness4);


	// Indirect and ambient lighting
	vec3 outColor;
	vec3 ambientContrib;
	vec3 iblDiffuse = vec3(0);
	vec3 iblSpecular = vec3(0);
	vec3 specular = vec3(0);
	{
		// ambient lighting (we now use IBL as the ambient term)
		vec3 F = FresnelWithRoughness(F0, F90, VdotH, roughness, envBRDF);

		//vec3 kS = F;
		vec3 kD = 1.0 - F;
		kD *= 1.0 - metalness;

		///
		#if (USE_ENVIRONMENT_DIFFUSE == 1) || (USE_ENVIRONMENT_SPECULAR == 1)
			#if (RENDERING_MODE == 0)
				//TextureEnvBlured(N, Rv, iblDiffuse, iblSpecular);	//needed for Intel GPU
			#endif
		#endif
		///

		#if (USE_ENVIRONMENT_DIFFUSE == 1)
		{
			#if 0
				vec3 iblDiffuseYCbCr = RGB2YCBCR * iblDiffuse;
				float sunAmbientLuma = dot(LUMA, sunAmbientModel.rgb);

				vec2 sunAmbientLumaLeeway = vec2(pbrParams[5]);

				iblDiffuseYCbCr.x = smoothclamp(iblDiffuseYCbCr.x,
					(1.0 - sunAmbientLumaLeeway.x) * sunAmbientLuma,
					(1.0 + sunAmbientLumaLeeway.y) * sunAmbientLuma);

				iblDiffuse = YCBCR2RGB * iblDiffuseYCbCr;
			#else
				iblDiffuse = mix(sunAmbientModel.rgb, iblDiffuse, pbrParams[5]);
			#endif
		}
		#else
			iblDiffuse = sunAmbientModel.rgb;
		#endif

		//vec4 debugColor = vec4(albedoColor.rgb ,1.0);
		vec3 diffuse = iblDiffuse * albedoColor * aoTerm;

		// sample both the pre-filter map and the BRDF lut and combine them together as per the Split-Sum approximation to get the IBL specular part.

		#if (RENDERING_MODE == 0)
			vec3 reflectionColor = SampleEnvironmentWithRoughness(Rv, roughness);
		#else
			vec3 reflectionColor = vec3(0.0);
		#endif

		#if (USE_ENVIRONMENT_SPECULAR == 1)
			reflectionColor = mix(reflectionColor, iblSpecular, roughness);
		#endif

		//vec3 specular = reflectionColor * (F * envBRDF.x + (1.0 - F) * envBRDF.y);

		// specular ambient occlusion (see Filament)
		float aoTermSpec = ComputeSpecularAOFilament(NdotV, aoTerm, roughness2);
		//vec3 specular = reflectionColor * mix(vec3(envBRDF.y), vec3(envBRDF.x), F);
		specular = reflectionColor * (F0 * envBRDF.x + F90 * envBRDF.y);
		specular *= aoTermSpec * energyCompensation;


		outSpecularColor += specular;

		ambientContrib = (kD * diffuse + specular);

		outColor = ambientContrib + dirContrib;
	}

	// final color
	outColor += emissiveness * albedoColor;
	//vec3 debugloscolor;
	#ifdef USE_LOSMAP
		vec2 losMapUV = worldVertexPos.xz;
		losMapUV /= mapSize.zw; //xz, xzPO2
		//debugloscolor = texture(losMapTex, losMapUV).rgb * 2.0 ;
		float losValue =  texture(losMapTex, losMapUV).r * 2.0;
		losValue = clamp(losValue,0.5, 1.0);

		outColor *= losValue;
		outSpecularColor.rgb *= losValue;
		emissiveness *= losValue;
	#endif

	vec4 debugColor = vec4(outColor.rgb ,1.0);
	#ifdef EXPOSURE
		outSpecularColor.rgb *= EXPOSURE;
		outColor *= EXPOSURE;
	#endif



	outColor = TONEMAP(outColor);

	if (BITMASK_FIELD(bitOptions, OPTION_MODELSFOG)) {
		outColor = mix(fogColor.rgb, outColor, fogFactor);
	}
	#ifdef REFLECT_DISCARD
		//if ((uint(drawPass) & 4u ) == 4u){ // reflections
			//if (worldVertexPos.y < -2.0) discard; // I cant figure out how clipspace works, so this is poor mans clip
		// AVOID THIS DISCARD LIKE THE PLAGUE, even DYNAMICALLY UNIFORM DISCARDS ARENT FREE!
		//}
	#endif

	outColor.rgb *= brightnessFactor; // this is to correct for lack of env mapping, the nastiest hack there has ever been...

	#ifdef CUS_CONSTRUCTION
		if (surface.w >= 0.0) outColor = buildColor(buildMode, surface, outColor, V, buildNormal);
	#endif

	// Only hovered fragments need the animated stripe, and only selected
	// fragments need the silhouette. Both flags can be set at once.
	if ((paletteAndSelection & 0x1800u) != 0u) {
		vec3 highlight = clamp(teamCol.rgb, 0.65, 1.0);
		if ((paletteAndSelection & 0x1000u) != 0u) {
			float stripe = fract(selectionHeight * (1.0 / 30.0) + simFrame * (2.0 / 40.0));
			outColor.rgb += stripe * highlight * 0.5;
		}
		if ((paletteAndSelection & 0x0800u) != 0u) {
			float edge = clamp(1.0 - selectionFacing, 0.0, 1.0);
			outColor.rgb += edge * edge * highlight;
		}
	}

	// CLOAK EFFECTS
	#if ENABLE_OPTION_HEALTH_TEXTURING 
		float cloakTime = worldVertexPos.w;
		if (abs(cloakTime) > 0.5){
			float cloakedness = 0.0;
			if (cloakTime > 0){
				cloakedness = clamp((timeInfo.x - cloakTime) / 15.0, 0.0, 1.0);
				//outColor.g = 1.0;
			}
			if (cloakTime < 0){
				cloakedness = 1.0 - clamp((timeInfo.x + cloakTime) / 15.0, 0.0, 1.0);
				//outColor.r = 1.0;
			}
			float sintime =	fract(simFrame * 0.02); // pulses every 3 seconds
			myPerlin.g = myPerlin.g * 0.5 + 0.5;
			texColor2.a = 1.0 - clamp(cloakedness*0.49, 0.0, 0.49);
			float perlinline1 = clamp(1.0 - 20* abs(myPerlin.g - fract(simFrame * 0.005)), 0.0, 1.0);
			float perlinline2 = clamp(1.0 - 20* abs(myPerlin.g - fract(simFrame * 0.005 +0.5)), 0.0, 1.0);
			float cloaknoise = cloakedness*perlinline1 + cloakedness*perlinline2;
			outColor.rgb += cloaknoise * 0.85;

			#if 1
			float dotcamera = dot(worldNormal, V);

			float highLightOpacity = clamp(1.0 - dotcamera, 0, 1);
			highLightOpacity = highLightOpacity * highLightOpacity;
			outColor.rgb = mix(outColor.rgb, teamCol.rgb * 3.0, highLightOpacity * cloakedness);
			
			//Add bloom to the perlin noise:
			outSpecularColor.rgb+= vec3(clamp(cloaknoise * 0.75,0.0,1.0));
			#endif
		} 
	#endif

	#if (RENDERING_MODE == 0)
		// Forward Rendering Mode
		fragData[0] = vec4(outColor, texColor2.a);
		//fragData[0] = vec4(vec3(aoTerm/1.3), texColor2.a);
		//fragData[0] = vec4(vec3(fract((shadowVertexPos.xyz )  ))	, 1.0); //debug
		//fragData[0] = vec4(vec3(fract(healthMix	))	, 1.0); //debug
		//fragData[0] = vec4(debugloscolor	, 1.0); //debug
		//fragData[0] = vec4(cameraView[0].z,cameraView[1].z,cameraView[2].z, 1.0); //debug
		//fragData[0] = vec4(SNORM2NORM(V), 1.0); //debug
		//fragData[0] = vec4(NORM2SNORM(worldNormal), 1.0); //debug
		//fragData[0] = vec4(vec3(worldTBN[2]), 1.0); //debug TBN
		#ifdef HASALPHASHADOWS
			if (texColor2.a < 0.5) discard;
		#endif
	#elif (RENDERING_MODE == 1)
		// Deferred Rendering Mode
		float alphaBin = (texColor2.a < 0.5) ? 0.0 : 1.0;

		outSpecularColor = TONEMAP(outSpecularColor);
		#ifdef HASALPHASHADOWS
			if (texColor2.a < 0.5) {
				discard;
				return;
			}
		#endif


		// Important note: even if you do not write any data in fragData, that will still write vec4(0.0) into that buffer.
		fragData[GBUFFER_NORMTEX_IDX] = vec4(SNORM2NORM(N), alphaBin);
		fragData[GBUFFER_DIFFTEX_IDX] = vec4(outColor, alphaBin);

		fragData[GBUFFER_SPECTEX_IDX] = vec4(outSpecularColor, alphaBin);

		#ifndef HASALPHASHADOWS
			// This seems to be a silly way of forcing no bloom on trees, as only trees HASALPHASHADOWS
			fragData[GBUFFER_EMITTEX_IDX] = vec4(vec3(albedoColor * emissiveness * 2.0) + outSpecularColor * 0.3, alphaBin);
		#endif
		fragData[GBUFFER_MISCTEX_IDX] = vec4(float(materialIndex) / 255.0, 0.0, 0.0, alphaBin);
	#endif
	#endif // CUS_LIGHTS_ONLY
}
#else //shadow pass
#line 25000

void main(void)
{
#ifdef CUS_CONSTRUCTION
	vec3 buildNormal;
	if (buildParams.x != 0.0) buildSurface(int(buildParams.x), buildNormal);
#endif
#ifdef HASALPHASHADOWS
	vec4 texColor2 = texture(texture2, uvCoords, 0); // note that we bind tex2 to pos0 here!
	if (texColor2.a < 0.5 ) discard;
#endif
}

//FLUTYISBROÁFélő[]
#endif
