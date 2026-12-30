#!/usr/bin/perl
# What a prefix means, independent of how its links are shaped (issue #6). Usage: parity-view.pl PREFIX IGNORE_REGEX
# One line per path under PREFIX, following directory symlinks, sorted by the caller:
#   d PATH                    a directory (a real one or a link to one)
#   l PATH -> TARGET          anything reached through a symlink: the real path it resolves to, relative to PREFIX
#   f PATH x|- HASH           a regular file reached without a symlink; the executable bit; under etc/ the SHA-256 of its text with PREFIX as @P
#   b PATH -> TEXT            a symlink that leads nowhere
# Paths matching IGNORE_REGEX are left out and not entered. `opt/NAME` is listed as one `l` and not entered (it is the keg again).
use strict; use warnings;
use Cwd qw(realpath); use Digest::SHA qw(sha256_hex);
my ($p, $ignore) = @ARGV;
$p = realpath($p) or die "no prefix\n";
my $re = qr/$ignore/;
my @out;
sub emit_file {
    my ($path, $rel) = @_;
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
}
# `seen` holds the real paths of the directories being walked, so a link that leads back up is not followed again
sub walk {
    my ($dir, $rel, $seen) = @_;
    opendir(my $dh, $dir) or return;
    my @names = grep { $_ ne "." && $_ ne ".." } readdir($dh);
    closedir $dh;
    for my $n (@names) {
        my $path = "$dir/$n";
        my $r = $rel eq "" ? $n : "$rel/$n";
        next if $r =~ $re;
        if (-d $path) {
            if ($r =~ m{^opt/[^/]+$}) { my $t = realpath($path); push @out, "l $r -> " . (defined $t && index($t, "$p/") == 0 ? substr($t, length($p) + 1) : "\@P" . ($t // "")); next }
            push @out, "d $r";
            my $real = realpath($path) // $path;
            next if $seen->{$real};
            $seen->{$real} = 1;
            walk($path, $r, $seen);
            delete $seen->{$real};
        } else { emit_file($path, $r) }
    }
}
walk($p, "", { $p => 1 });
print "$_\n" for sort @out;
