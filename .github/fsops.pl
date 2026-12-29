#!/usr/bin/perl
# What one file system call costs here, in microseconds: the calls the keg stage makes (docs/PERFORMANCE.md step 8,
# docs/PLAN.md N4). One process, so there is no spawn cost in the figures. usage: fsops.pl DIR [N]
use strict;
use warnings;
use Time::HiRes qw(time);
use File::Path qw(make_path remove_tree);

my $root = shift or die "usage: fsops.pl DIR [N]\n";
my $n = shift // 5000;
remove_tree($root);
make_path("$root/src", "$root/dst");
for my $i (1 .. $n) { open(my $f, '>', "$root/src/f$i") or die; print $f "x" x 100; close $f; }

sub bench {
    my ($name, $count, $code) = @_;
    my $t0 = time();
    $code->($_) for 1 .. $count;
    my $us = (time() - $t0) * 1e6 / $count;
    printf "%-26s %8.2f us/call (%d calls)\n", $name, $us, $count;
}

bench("mkdir", $n, sub { mkdir "$root/dst/d$_[0]" or die });
bench("link (hard link)", $n, sub { link "$root/src/f$_[0]", "$root/dst/l$_[0]" or die });
bench("symlink", $n, sub { symlink "../src/f$_[0]", "$root/dst/s$_[0]" or die });
bench("lstat, present", $n, sub { lstat "$root/dst/s$_[0]" or die });
bench("lstat, absent", $n, sub { lstat "$root/dst/none$_[0]" });
bench("readlink", $n, sub { readlink "$root/dst/s$_[0]" // die });
bench("rename", $n, sub { rename "$root/dst/s$_[0]", "$root/dst/r$_[0]" or die });
bench("unlink", $n, sub { unlink "$root/dst/r$_[0]" or die });
bench("rmdir", $n, sub { rmdir "$root/dst/d$_[0]" or die });
remove_tree($root);
