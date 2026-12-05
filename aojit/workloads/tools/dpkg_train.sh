# dpkg-deb recording workload: build, inspect and extract .deb packages (gzip / xz / none compression),
# the way Minis Root builds and unpacks tweak packages.
f() { echo "FAIL dpkg: $*"; }
W=/tmp/dpkgwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
for n in 1 2 3; do
    P=pkg$n; mkdir -p $P/DEBIAN $P/usr/share/pkg$n $P/usr/bin
    printf 'Package: com.example.pkg%s\nVersion: 1.%s-1\nArchitecture: iphoneos-arm64\nMaintainer: agent\nDescription: test %s\nDepends: firmware (>= 15.0)\n' $n $n $n > $P/DEBIAN/control
    printf '#!/bin/sh\necho postinst\n' > $P/DEBIAN/postinst; chmod 755 $P/DEBIAN/postinst
    cp -R /usr/lib/python3.12/json /usr/lib/python3.12/email $P/usr/share/pkg$n/
    cp /bin/busybox $P/usr/bin/tool$n
done
for c in gzip xz none; do
    dpkg-deb --root-owner-group -Z$c -b pkg1 p1-$c.deb > /dev/null || f "build $c"
    dpkg-deb -I p1-$c.deb > /dev/null && dpkg-deb -c p1-$c.deb | wc -l > /dev/null || f "inspect $c"
    rm -rf x && dpkg-deb -x p1-$c.deb x && cmp -s x/usr/bin/tool1 /bin/busybox || f "extract $c"
done
dpkg-deb --root-owner-group -b pkg2 . > /dev/null && dpkg-deb --root-owner-group -b pkg3 . > /dev/null || f "build dir"
for d in *.deb; do dpkg-deb -f $d Package Version > /dev/null; dpkg-deb --ctrl-tarfile $d | tar tf - > /dev/null; dpkg-deb --fsys-tarfile $d | tar tf - | wc -l > /dev/null; done
dpkg-deb -R p1-xz.deb raw && [ -f raw/DEBIAN/control ] || f raw-extract
dpkg-deb -e p1-gzip.deb ctl && grep -q pkg1 ctl/control || f control
cd /; rm -rf $W
echo dpkg-train-ok
