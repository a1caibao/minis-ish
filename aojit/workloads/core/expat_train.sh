# libexpat recording workload: the XML paths python reaches through pyexpat (ElementTree parse,
# iterparse, XMLPullParser, SAX, minidom, plistlib, xmlrpc), namespaces, entities and big documents.
python3 - <<'PY' || echo "FAIL expat: python"
import io, plistlib, random, xml.dom.minidom as minidom, xml.etree.ElementTree as ET, xml.sax, xmlrpc.client, pyexpat
random.seed(5)
def doc(n):
    parts = ['<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE feed [<!ENTITY co "Example &amp; Co">]>',
             '<feed xmlns="http://www.w3.org/2005/Atom" xmlns:m="urn:meta">']
    for i in range(n):
        parts.append(f'<entry id="{i}" m:score="{random.random():.4f}"><title>Item {i} &co; &lt;b&gt;</title>'
                     f'<m:tags><m:t>a{i % 7}</m:t><m:t>b{i % 11}</m:t></m:tags><![CDATA[raw <data> {i}]]>'
                     f'<summary>ünïcødé ✓ {"x" * (i % 50)}</summary></entry>')
    parts.append('</feed>')
    return '\n'.join(parts).encode()
big = doc(20000)
root = ET.fromstring(big)
ns = {'a': 'http://www.w3.org/2005/Atom', 'm': 'urn:meta'}
assert len(root.findall('a:entry', ns)) == 20000
assert sum(1 for _ in root.iterfind('.//m:t', ns)) == 40000
n = 0
for ev, el in ET.iterparse(io.BytesIO(big), events=('start', 'end', 'start-ns')):
    if ev == 'end' and el.tag.endswith('entry'):
        n += 1; el.clear()
assert n == 20000
pp = ET.XMLPullParser(events=('end',))
for i in range(0, len(big), 4096):
    pp.feed(big[i:i + 4096]); sum(1 for _ in pp.read_events())
pp.close()
class H(xml.sax.ContentHandler):
    def __init__(s): super().__init__(); s.n = 0; s.chars = 0
    def startElement(s, name, attrs): s.n += 1
    def characters(s, c): s.chars += len(c)
h = H(); xml.sax.parseString(big, h); assert h.n > 100000
d = minidom.parseString(doc(2000)); d.toprettyxml()[:10]; d.getElementsByTagName('entry').length
for i in range(200):
    p = pyexpat.ParserCreate(namespace_separator='}'); cnt = [0]
    p.StartElementHandler = lambda n, a: cnt.__setitem__(0, cnt[0] + 1)
    p.Parse(doc(20), True)
pl = {'name': 'x', 'items': list(range(2000)), 'nested': {'a': [1.5, True, 'ü']}}
for _ in range(20): assert plistlib.loads(plistlib.dumps(pl, fmt=plistlib.FMT_XML)) == pl
for _ in range(200): xmlrpc.client.loads(xmlrpc.client.dumps(({'k': [1, 2, 'three'], 'f': 2.5},), 'm'))
try:
    ET.fromstring(b'<a><b></a>'); raise SystemExit('FAIL expat: malformed XML accepted')
except ET.ParseError:
    pass
ET.tostring(root)[:10]
print('expat ok')
PY
echo expat-train-ok
