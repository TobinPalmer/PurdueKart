# Campus surface detail

`campus-detail.png` packs photographic diffuse and displacement detail from [Poly Haven](https://polyhaven.com/) under [CC0](https://polyhaven.com/license).

| Channel | Scan | Creator | Use |
| --- | --- | --- | --- |
| Red | [Asphalt Track](https://polyhaven.com/a/asphalt_track) | Dimitrios Savva | Two-metre asphalt repeat |
| Green | [Sparse Grass](https://polyhaven.com/a/sparse_grass) | Amal Kumar | Two-metre turf repeat |
| Blue | [Red Brick 03](https://polyhaven.com/a/red_brick_03) | Rob Tuytel | Four brick-face crops |
| Alpha | [Sandstone Blocks 08](https://polyhaven.com/a/sandstone_blocks_08) | Rob Tuytel | Stone-face crop for limestone and paving |

The scans were resized to fit a 512 × 512 RGBA image, converted to signed luminance and blended with their height maps. The ground and stone channels were made periodic. Brick-face crops have neutral borders and are placed within the running-bond courses in the shader. Alpha stores stone detail and has no transparency role. Import the texture as linear data with mipmaps, without alpha processing.
