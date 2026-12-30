#!/usr/bin/perl
# What a prefix means, independent of how its links are shaped (issue #6). Usage: parity-view.pl PREFIX IGNORE_REGEX
# One line per path under PREFIX, following directory symlinks, sorted by the caller:
#   d PATH                    a directory (a real one or a link to one)
#   l PATH -> TARGET          anything reached through a symlink: the real path it resolves to, relative to PREFIX
#   f PATH x|- HASH           a regular file reached without a symlink; the executable bit; under etc/ the SHA-256 of its text with PREFIX as @P
#   b PATH -> TEXT            a symlink that leads nowhere
# Paths matching IGNORE_REGEX are left out and not entered. `opt/NAME` is listed as one `l` and not entered (it is the keg again).
use strict; use warnings;
use File::Find; use Cwd qw(realpath); use Digest::SHA qw(sha256_hex);
my ($p, $ignore) = @ARGV;
$p = realpath($p) or die "no prefix\n";
my $re = qr/$ignore/;
my @out;
find({ no_chdir => 1, follow_fast => 1, follow_skip => 2, preprocess => sub { @_ }, wanted => sub {
    my $path = $File::Find::name;
    return if $path eq $p;
    my $rel = substr($path, length($p) + 1);
    if ($rel =~ $re) { $File::Find::prune = 1; return }
    if (-d $path) {
        if ($rel =~ m{^opt/[^/]+$}) { my $r = realpath($path); push @out, "l $rel -> " . (defined $r && index($r, "$p/") == 0 ? substr($r, length($p) + 1) : "\@P" . ($r // "")); $File::Find::prune = 1; return }
        push @out, "d $rel"; return;
    }
    if (-l $path && !-e $path) { push @out, "b $rel -> " . readlink($path); return }
    my $real = realpath($path) // $path;
    if ($real ne $path) {
        my $t = index($real, "$p/") == 0 ? substr($real, length($p) + 1) : $real;
        push @out, "l $rel -> $t"; return;
    }
    my $x = (-x $path) ? "x" : "-";
    my $h = "-";
    if ($rel =~ m{^etc/}) {
        open(my $fh, "<:raw", $path) or do { push @out, "f $rel $x unreadable"; return };
        local $/; my $c = <$fh>; close $fh;
        $c =~ s/\Q$p\E/\@P/g; $h = sha256_hex($c);
    }
    push @out, "f $rel $x $h";
}}, $p);
print "$_\n" for sort @out;
