# Plain Asphalt PBR

**Clean Asphalt**, Dimitrios Savva, Poly Haven
<https://polyhaven.com/a/clean_asphalt>, CC0 1.0 Universal
<https://creativecommons.org/publicdomain/zero/1.0/>.

Input: already-downloaded `clean_asphalt_2k.blend.zip`
SHA-256 `a7dbd01323e7f7d643d447bab5fc6dacbba7a6e07dcec4b6ce9321ee9e432b97`.
Only its four texture byte entries were extracted; the .blend was not opened
or executed. Local earlier 1024² and 512² derivative files unchanged.

| Output | Resolution | Source/processing | SHA-256 |
|---|---|---|---|
| plain_asphalt_diffuse_2k.jpg | 2048² | exact original diffuse JPEG | 9d58f263b695c268e391aa39ea2f6b30ab9f36d279715cc78593a4d43368039c |
| plain_asphalt_pbr_2k.png | 2048² RGBA8 | R/G = normalized OpenGL normal XY remapped to 0–1; B = linear roughness; A = clamped source height remapped from [0.35,0.59] | f222f465491eb1af8424851d0477e3fc69c75746fcf76b46c74a7550ec6604d9 |

Original median source diffuse RGB approximately 0.267, 0.271, 0.275 (sRGB);
normal channel XY standard deviations 0.047, 0.049; roughness median 0.660 and
range 0.526–0.756; height median 0.424, source height standard deviation 0.016.
Shader uses 2.1 m tile scale from source page; two continuous phase samples
suppress obvious repeating seams, preserves grain using a subtle cool-gray
grade, reconstructs Z from packed normals, and samples source roughness
without metallic or rain/puddle effects. Height modulates aggregate shading
only, not actual displaced road geometry or tire physics. Mipmaps and
anisotropic filtering are requested. Source images are not site example
renders, which Poly Haven does not include in its CC0 asset license.
Visual contrast, mip behavior and performance must still be measured on
a rendered GPU build before judging actual appearance.

Reproduction preparation script: `.checks/asphalt-pbr/prepare_maps.py`,
using local existing Blender only in safe background mode; no downloads.
