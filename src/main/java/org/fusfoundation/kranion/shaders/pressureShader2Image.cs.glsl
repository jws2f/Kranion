/*
 * The MIT License
 *
 * Copyright 2016 Focused Ultrasound Foundation.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */
#version 430
#extension GL_ARB_compute_shader : enable
#extension GL_ARB_shader_storage_buffer_object : enable

//uniform vec3        sample_point;
uniform vec3        steering;

uniform int         imageSizeX;
uniform int         imageSizeY;
uniform float       sampleWidthX;
uniform float       sampleWidthY;
uniform vec3        rowVec;
uniform vec3        colVec;

uniform float       boneSpeed;
uniform float       waterSpeed;
uniform int         elementCount;
uniform float       phaseCorrectAmount; // 0 to 1
uniform float       frequency; // in Hz
uniform float       offAxisSigma; // in mm
uniform float       nearFieldWindowSigma; // in wavelengths
uniform float       farFieldWindowSigma; // in wavelengths
uniform float       pressureScale;

uniform int         returnMagnitude;

struct elemStart{
         vec4 pos;
         vec4 dir;
};

struct elemEnd{
         vec4 pos[6]; // calculated by the refraction path shader in previous step
};

struct elemDistance {
		float dist;
                float sdr;
                float incidentAngle;
                float skullThickness;
                float sdr2;
                float normSkullThickness;
                float skullTransmissionCoeff;
};

struct pressureRecord {
            float   pressure;
};

struct skullParams {
    float corticalBoneSpeed;
    float averageBoneSpeed;
    float innerCorticalBoneSpeed;
};

layout(std430, binding=0) buffer elements{
            elemStart e[];
};

layout(std430, binding=1) buffer elementRays{
            elemEnd r[];
};

layout(std430, binding=2) buffer elementRayDistance{
            elemDistance d[];
};

layout(std430, binding=3) buffer resultPressure{
            pressureRecord p[];
};

layout(std430, binding=4) buffer outputPhase{
		float outPhase[];
};

layout(std430, binding=5) buffer skullParamsPerElement{
		skullParams boneSpeeds[];
};

layout(std430, binding=6) buffer pressureImage {
                float pressureValues[];
};


// compute shader dispatch layout
layout (local_size_x = 4, local_size_y = 4, local_size_z = 1) in;

#define M_PI 3.1415926535897932384626433832795

#define BONE_SPEED 3400000.0 // mm/s
#define WATER_SPEED 1482000.0 // mm/s
//#define CENTER_FREQ 670000.0 // 220000

float remap( float minval, float maxval, float curval )
{
    return clamp (( curval - minval ) / ( maxval - minval ), 0, 1);
}

float blend( float minval, float maxval, float amount )
{
    return (maxval - minval)*amount + minval;
}

vec3 GetClosestPoint(vec3 A, vec3 B, vec3 P)
{
    vec3 AP = P - A;
    vec3 AB = B - A;
    float ab2 = AB.x*AB.x + AB.y*AB.y + AB.z*AB.z;
    float ap_ab = AP.x*AB.x + AP.y*AB.y + AP.z*AB.z;
    float t = ap_ab / ab2;

    t = clamp(t, 0, t);

    vec3 Closest = A + AB * t;
    return Closest;
}

float j1(float x) {
    if (x==0.0) return 0.0;
    return sin(x)/(x*x) - cos(x)/x;
}

void main()
{
    uint gidx = gl_GlobalInvocationID.x; // which field sample we are
    uint gidy = gl_GlobalInvocationID.y; // which field sample we are

    if (gidx >= imageSizeX || gidy >= imageSizeY) return;

    int voxelCount = imageSizeX * imageSizeY;
    uint voxelIndex = gidx + gidy*imageSizeX;


    float pressureSumReal = 0.0;
    float pressureSumImag = 0.0;

    float nx = gidx;
    float ny = gidy;
    float xscale = -(nx - (imageSizeX-1)/2)*sampleWidthX;
    float yscale = -(ny - (imageSizeY-1)/2)*sampleWidthY;

    vec3 sample_point = xscale*rowVec + yscale*colVec;

    for (int i=0; i<elementCount; i++) {

        float pressureReal = 0.0;
        float pressureImag = 0.0;

        vec3 rayStart = e[i].pos.xyz;
        vec3 pos1 = r[i].pos[2].xyz; // point on the outside of the skull
        vec3 pos2 = r[i].pos[3].xyz; // point on the inside of the skull w/ refraction
        vec3 rayEnd = r[i].pos[5].xyz; // closest point to focal spot

// somehow the coordinate handedness is flipped?
rayStart.x = -rayStart.x;
pos1.x = -pos1.x;
pos2.x = -pos2.x;
rayEnd.x = -rayEnd.x;


        float skullThickness = length(pos2 - pos1);
        float finalRaySegmentDistance = d[i].dist; // -1 indicates ineffective element

        if (finalRaySegmentDistance >= 0) {



            float phase = outPhase[i];


            float r = distance(rayStart, pos1)/(waterSpeed*1000.0)
                        + skullThickness/(boneSpeeds[i].averageBoneSpeed*1000.0)
                        + distance(pos2, sample_point - steering)/(waterSpeed*1000.0);

// If we want time windowing for later
//            float tof = distance(rayStart, pos1)/(waterSpeed*1000.0)
//                        + skullThickness/(boneSpeeds[i].averageBoneSpeed*1000.0)
//                        + distance(pos1, rayEnd)/(waterSpeed*1000.0);

            // skull phase correction
             phase = phaseCorrectAmount * 2.0 * M_PI * frequency * (skullThickness/(waterSpeed*1000.0) - skullThickness/(boneSpeeds[i].averageBoneSpeed*1000.0));

//            vec3 a = sample_point - pos1;
//            vec3 b = rayEnd - pos1;

            vec3 closest = GetClosestPoint(pos2, rayEnd, vec3(0));
            vec3 closestSteered = GetClosestPoint(pos2, rayEnd, steering);
            float offAxisDist = length(closest - sample_point);

            // add steering phase
            phase -= 2.0 * M_PI * frequency * ((distance(pos2, closest) - distance(pos2, closestSteered))/(waterSpeed*1000.0));



            float arg1 = 2.0 * M_PI * frequency * (r) + phase;

// If we want time windowing for later
//            float cycleTime = 1/(frequency);
//            float sigma = (r-tof) > 0 ? cycleTime*farFieldWindowSigma : cycleTime*nearFieldWindowSigma;
//
//            float windowArg = (r-tof)/sigma;
//            float window = exp(-0.5 * windowArg * windowArg);

            float offAxisArg = (offAxisDist)/offAxisSigma;
            float offAxisWindow = exp(-0.5 * offAxisArg * offAxisArg);

            pressureReal =  offAxisWindow * -cos(arg1)/(arg1); // real part
            pressureImag =  offAxisWindow *  sin(arg1)/(arg1); // imaginary part



        }
        else {
            pressureReal = 0.0;
            pressureImag = 0.0;
        }

        pressureSumReal += pressureReal;
        pressureSumImag += pressureImag;

     } // end loop over element sample rays

     pressureSumReal *= pressureScale/elementCount;
     pressureSumImag *= pressureScale/elementCount;

     // can request to return magnitude in the real value position
     pressureValues[voxelIndex] = returnMagnitude == 1 ? length(vec2(pressureSumReal, pressureSumImag)) : pressureSumReal;
     pressureValues[voxelCount + voxelIndex] = pressureSumImag;

}