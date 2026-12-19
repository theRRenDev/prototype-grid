// World-space triplanar prototype grid (Unreal-style greybox) for URP, lit by main light + ambient.
Shader "RRen/PrototypeGrid"
{
    Properties
    {
        _BaseColor ("Base Color", Color) = (0.62, 0.62, 0.62, 1)
        _CellSize ("Large Cell Size (m)", Float) = 1
        _Subdivisions ("Subdivisions Per Cell", Float) = 4
        _LineWidth ("Line Width (m)", Range(0.001, 0.1)) = 0.02
        _LineColor ("Line Color", Color) = (0.22, 0.22, 0.22, 1)
        _CheckerContrast ("Checker Contrast", Range(0, 0.5)) = 0.12
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _BaseColor;
                half4 _LineColor;
                float _CellSize;
                float _Subdivisions;
                float _LineWidth;
                half _CheckerContrast;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS : NORMAL;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
            };

            Varyings Vert(Attributes input)
            {
                Varyings output;
                output.positionWS = TransformObjectToWorld(input.positionOS.xyz);
                output.normalWS = TransformObjectToWorldNormal(input.normalOS);
                output.positionCS = TransformWorldToHClip(output.positionWS);
                return output;
            }

            // 1 on a grid line, 0 away from it; uv is in meters, spacing is meters between lines.
            float LineMask(float2 uv, float spacing, float width)
            {
                float2 f = frac(uv / spacing);
                float2 distToLine = min(f, 1.0 - f) * spacing;
                float2 aa = max(fwidth(uv), 1e-5);
                float2 mask = 1.0 - smoothstep(width * 0.5, width * 0.5 + aa, distToLine);
                return max(mask.x, mask.y);
            }

            half4 Frag(Varyings input) : SV_Target
            {
                float3 normalWS = normalize(input.normalWS);
                float3 absN = abs(normalWS);
                // Project along the dominant axis so every face gets an undistorted grid.
                float2 uv = absN.y >= absN.x && absN.y >= absN.z ? input.positionWS.xz
                          : absN.x >= absN.z ? input.positionWS.zy : input.positionWS.xy;

                float2 cell = floor(uv / _CellSize);
                float checker = fmod(abs(cell.x + cell.y), 2.0);
                half3 albedo = _BaseColor.rgb * (1.0 - _CheckerContrast * checker);

                float major = LineMask(uv, _CellSize, _LineWidth);
                float minor = LineMask(uv, _CellSize / max(_Subdivisions, 1.0), _LineWidth * 0.5) * 0.5;
                albedo = lerp(albedo, _LineColor.rgb, saturate(max(major, minor)));

                Light mainLight = GetMainLight(TransformWorldToShadowCoord(input.positionWS));
                half3 lighting = mainLight.color * mainLight.shadowAttenuation * saturate(dot(normalWS, mainLight.direction));
                lighting += SampleSH(normalWS);
                return half4(albedo * lighting, 1.0);
            }
            ENDHLSL
        }

        UsePass "Universal Render Pipeline/Lit/ShadowCaster"
        UsePass "Universal Render Pipeline/Lit/DepthOnly"
        UsePass "Universal Render Pipeline/Lit/DepthNormals"
    }
}
