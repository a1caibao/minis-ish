# perl (libperl) recording workload: text processing, regexes, hashes, sort, sprintf, file I/O,
# core modules (JSON::PP, Data::Dumper, Digest, Storable, POSIX, List::Util, Time::Piece, File::Find), one-liners.
f() { echo "FAIL perl: $*"; }
W=/tmp/perlwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
perl -e 'srand(1); for (1..100000) { printf "%s [%s] id=%d user=u%03d %s\n", ($_ % 7 ? "INFO" : "WARN"), (rand() < 0.1 ? "ERROR" : "ok"), $_, int(rand(900)), (rand() < 0.5 ? "GET /api/v1/items" : "POST /api/v2/login") }' > log.txt || f gen
perl -ne '$c{$1}++ if /user=(u\d+)/; END { print scalar(keys %c), "\n" }' log.txt > /dev/null || f "-ne"
perl -lane '$s += $F[2] =~ s/id=//r; END { print $s }' log.txt > /dev/null || f "-lane"
perl -pe 's/(\d+)/<$1>/g; tr/a-z/A-Z/' log.txt | tail -1 > /dev/null || f "-pe"
perl -i.bak -pe 's/ERROR/E/' log.txt && [ -f log.txt.bak ] || f "-i"
perl - <<'PL' || f script
use strict; use warnings;
use JSON::PP; use Data::Dumper; use Digest::MD5 qw(md5_hex); use Digest::SHA qw(sha256_hex); use Storable qw(freeze thaw);
use POSIX qw(floor strftime); use List::Util qw(sum max shuffle reduce); use Time::Piece; use File::Find; use File::Temp qw(tempfile);
use Encode qw(encode decode); use MIME::Base64; use Scalar::Util qw(blessed reftype); use Text::Wrap; use Getopt::Long;
my %h; open(my $fh, '<', 'log.txt') or die;
while (my $l = <$fh>) { if ($l =~ /^(\w+) \[(\w+)\] id=(\d+) user=(u\d+) (GET|POST) (\S+)$/) { push @{$h{$4}}, $3; } }
close $fh;
my @top = (sort { @{$h{$b}} <=> @{$h{$a}} || $a cmp $b } keys %h)[0..9];
my $json = JSON::PP->new->canonical->pretty;
my $data = { users => { map { $_ => scalar @{$h{$_}} } @top }, list => [1..2000], nested => { a => [ { b => 'c' } ] } };
my $s = $json->encode($data); my $back = $json->decode($s); die unless $back->{list}[1999] == 2000;
local $Data::Dumper::Sortkeys = 1; my $d = Dumper($data); die unless length $d > 1000;
my $t = thaw(freeze($data)); die unless $t->{nested}{a}[0]{b} eq 'c';
md5_hex($s); sha256_hex($s); encode_base64($s); decode('UTF-8', encode('UTF-8', "ünïcødé ✓"));
my @n = shuffle(1..50000); my $sum = sum(@n); my $mx = max(@n); my $r = reduce { $a + $b } @n; die unless $sum == $r;
my @sorted = sort { $a <=> $b } @n; my %seen; my @u = grep { !$seen{$_ % 1000}++ } @n;
my $str = join(',', map { sprintf('%05.1f', $_ / 3) } 1..20000); my @parts = split /,/, $str;
my $cnt = () = $str =~ /\b(\d{3})\.\d\b/g; (my $x = $str) =~ s/(\d+)\.(\d)/$2.$1/g;
my $files = 0; find(sub { $files++ if /\.pm$/ }, '/usr/share/perl5/core_perl');
strftime('%Y-%m-%d', localtime); Time::Piece->strptime('2026-12-05', '%Y-%m-%d')->epoch;
package Obj { sub new { bless { v => $_[1] }, $_[0] } sub v { $_[0]{v} } } my @o = map { Obj->new($_) } 1..20000; my $tot = sum(map { $_->v } @o);
eval { die { code => 42 } }; die unless $@->{code} == 42;
my $w = wrap('', '  ', 'word ' x 100); die 'wrap' unless ($w =~ tr/\n//) > 3;
print "perl ok $files $cnt\n";
PL
cd /; rm -rf $W
echo perl-train-ok
