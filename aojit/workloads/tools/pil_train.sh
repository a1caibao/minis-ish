# Pillow / libwebp / libjpeg recording workload (light): MinisRoot's pillow.py, one round (decode,
# Lanczos resize, filters, JPEG/WebP encode and decode) and a thumbnail pass.
python3 /tmp/aojit/tools/pillow.py 1 > /dev/null || echo "FAIL pil: pillow.py"
python3 -c "
from PIL import Image
import glob, io
n = 0
for p in sorted(glob.glob('/tmp/aojit/pil/in/*'))[:3]:
    im = Image.open(p); im.thumbnail((320, 320)); b = io.BytesIO(); im.convert('RGB').save(b, 'JPEG', quality=80, progressive=True)
    Image.open(io.BytesIO(b.getvalue())).draft('RGB', (80, 80)); b2 = io.BytesIO(); im.convert('RGB').save(b2, 'WEBP', quality=75)
    Image.open(io.BytesIO(b2.getvalue())).load(); n += 1
print('thumbs', n)" || echo "FAIL pil: thumbnails"
echo pil-train-ok
