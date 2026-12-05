# Pillow / libwebp / libjpeg recording workload: pil/pil_train.sh of ish-arm64 plus MinisRoot's
# pillow.py (decode, Lanczos resize, filters, JPEG/WebP encode and decode) and a thumbnail pass.
sh /tmp/aojit/pil/pil_train.sh > /tmp/pil.out 2>&1 || { echo "FAIL pil: exit $?"; tail -5 /tmp/pil.out; }
python3 /tmp/aojit/tools/pillow.py 2 > /dev/null || echo "FAIL pil: pillow.py"
python3 -c "
from PIL import Image
import glob, io
n = 0
for p in sorted(glob.glob('/tmp/aojit/pil/in/*'))[:4]:
    im = Image.open(p); im.thumbnail((320, 320)); b = io.BytesIO(); im.convert('RGB').save(b, 'JPEG', quality=80, progressive=True)
    Image.open(io.BytesIO(b.getvalue())).draft('RGB', (80, 80)); n += 1
print('thumbs', n)" || echo "FAIL pil: thumbnails"
echo pil-train-ok
