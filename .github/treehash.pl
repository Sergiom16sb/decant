#!/usr/bin/perl
# Digest of one keg: every file (mode and SHA-256), every symlink (target), every directory, and the links the
# ledger holds for it, which arrive on stdin as "path target" lines. Prints "<entries> <sha256 of the sorted lines>".
# usage: treehash.pl CELLAR_KEG_DIR < ledger_links
use strict;
use warnings;
use Digest::SHA qw(sha256_hex);
use File::Find;

my $root = shift or die "usage: treehash.pl DIR\n";
my @lines;
find({ no_chdir => 1, wanted => sub {
    my $p = $File::Find::name;
    return if $p eq $root;
    (my $rel = $p) =~ s{^\Q$root\E/}{};
    my @s = lstat($p) or die "lstat $p: $!";
    if (-l _) { push @lines, "L $rel " . readlink($p); }
    elsif (-d _) { push @lines, "D $rel"; }
    else {
        open(my $f, '<:raw', $p) or die "open $p: $!";
        my $d = Digest::SHA->new(256);
        $d->addfile($f);
        push @lines, sprintf("F %04o %s %s", $s[2] & 07777, $d->hexdigest, $rel);
    }
}}, $root);
while (my $l = <STDIN>) { chomp $l; push @lines, "K $l"; }
@lines = sort @lines;
print scalar(@lines), " ", sha256_hex(join("\n", @lines) . "\n"), "\n";
