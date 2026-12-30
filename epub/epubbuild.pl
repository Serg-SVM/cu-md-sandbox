#!/usr/bin/perl -CA
use warnings;
use strict;
use utf8::all;
use XML::Parser;
use Tie::IxHash;
use File::Basename;
use File::Temp qw/tempdir/;
use Archive::Zip qw(:ERROR_CODES :CONSTANTS);

# take a forder with manifest.xml file and construct the EPUB liturgical book
# use the cumd processor as a backend

my $input = $ARGV[0];
die "Manifest file not found" unless (-e "$input/manifest.xml");

############# BEGIN PARSING SUBS ###############
my %metadata = ();
tie my %chapters, "Tie::IxHash"; # a hash for storing the chapters in sequential order

sub default {
	return;
}

sub text {
	return;
}

sub startElement {
	my( $parseinst, $element, %attrs ) = @_;
	SWITCH: {
		if ($element eq "meta") {
			# this is a meta information tag
			# push its contents into the meta hash
			$metadata{$attrs{name}} = $attrs{content};
			last SWITCH;
		}
		if ($element eq "chapter") {
			# this gives us the chapter name of the appropriate file
			$chapters{$attrs{file}} = $attrs{name};
			last SWITCH;
		}
	};
}

sub endElement {
	my ($parseinst, $elem) = @_;
	return;
}
####### END OF PARSING SUBS #####################

my $outputdir = ".";
my $parser = new XML::Parser(ErrorContext => 2);
$parser->setHandlers(	Start   => \&startElement,
			End     => \&endElement,
			Char    => \&text,
			Default => \&default);
$parser->parsefile("$input/manifest.xml");

# set up parameters
my $title = $metadata{title};
my $output = $metadata{latin} . $metadata{year};
my($filename, $dirs, $suffix) = fileparse("$input/manifest.xml");
my $tmp = tempdir(CLEANUP => 0);

# create Index file
open (OUTPUT, ">:encoding(UTF-8)", "$tmp/index.xhtml") || die "Cannot write to output file: $!";
print OUTPUT qq(<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
	<title>$title</title>
	<meta name="viewport" content="width=device-width"/>
	<link rel="stylesheet" href="css/book.css"/>
</head>
<body>
);

print OUTPUT qq(<p class="cc">$title</p>\n);
print OUTPUT qq(<p class="cc">$metadata{publisher}, $metadata{year}</p>\n);
print OUTPUT qq(<p class="cc">Contents</p>\n);
print OUTPUT qq(<ul>\n);
foreach my $chapter (keys %chapters) {
    print OUTPUT qq(<li><a href="$chapter.xhtml" id="i$chapter">$chapters{$chapter}</a></li>\n);
}
print OUTPUT qq(
</ul>
</body>
</html>);
close (OUTPUT);

my $j = 0;
my $haveBukvitsa = 0;
foreach my $chapter (keys %chapters) {
    system ("cumd -e footnotes $dirs/chapters/$chapter.md toomp.html");
    # now create the HTML file
	open (OUTPUT, ">:encoding(UTF-8)", "$tmp/$chapter.xhtml") || die "Cannot write to output file: $!";
	print OUTPUT qq(<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
	<title>$chapters{$chapter}</title>
	<meta name="viewport" content="width=device-width"/>
	<link rel="stylesheet" href="css/book.css"/>
</head>
<body>
);
	# navigation panel
	print OUTPUT qq(
<div class="nav"><table><tr>);
	print OUTPUT $j == 0 ? qq(<td>&lt;&lt;&#160;Назад</td>) : qq(<td><a href=") . (keys(%chapters))[$j - 1] . qq(.xhtml">&lt;&lt;&#160;Назад</a></td>);
	print OUTPUT qq(<td><a href="index.xhtml#i$chapter">Содержание</a></td>);
	print OUTPUT $j == scalar keys(%chapters) - 1 ? qq(<td>Вперед&#160;&gt;&gt;</td>) : qq(<td><a href=") . (keys(%chapters))[$j + 1] . qq(.xhtml">Вперед&#160;&gt;&gt;</a></td>);
	print OUTPUT qq(</tr></table></div>\n);
	print OUTPUT qq(<div class="cu">\n);
	# here goes the file
	open (TOOMP, "<:encoding(UTF-8)", "toomp.html") || die "Cannot read from toomp: $!";
	while (<TOOMP>) {
		my $s = $_;
		$s =~ s/<red>/<span class="r">/g;
		$s =~ s/<\/red>/<\/span>/g;
		$s =~ s/<anchor [^>]*page="(\d+)"><\/anchor>/<a id='pg$1'><\/a>/g;
		$s =~ s/<wide>/<span class="w">/g;
		$s =~ s/<\/wide>/<\/span>/g;
		$haveBukvitsa |= ($s =~ s/<bukvitsa>/<span class="bu">/g);
		$s =~ s/<\/bukvitsa>/<\/span>/g;
		$s =~ s/ href="(.*?)[.]md(#.*?)?"/ href="$1.xhtml$2"/g;
		print OUTPUT $s;
	}
	close (TOOMP);
	unlink "toomp.html";
	# bottom navigation panel
	print OUTPUT qq(
</div>
<div class="nav"><table><tr>);
	print OUTPUT $j == 0 ? qq(<td>&lt;&lt;&#160;Назад</td>) : qq(<td><a href=") . (keys(%chapters))[$j - 1] . qq(.xhtml">&lt;&lt;&#160;Назад</a></td>);
	print OUTPUT qq(<td><a href="index.xhtml">Содержание</a></td>);
	print OUTPUT $j == scalar keys(%chapters) - 1 ? qq(<td>Вперед&#160;&gt;&gt;</td>) : qq(<td><a href=") . (keys(%chapters))[$j + 1] . qq(.xhtml">Вперед&#160;&gt;&gt;</a></td>);
	print OUTPUT qq(</tr></table></div>\n);
	print OUTPUT qq(
</body>
</html>);
	close (OUTPUT);
	$j++;
}

my ($sc,$mi,$hr,$dy,$mo,$yr,$wd,$yd,$is) = gmtime();
$yr += 1900;
$mo += 1;
my $now = sprintf("%04d-%02d-%02dT%02d:%02d:%02d+00:00", $yr, $mo, $dy, $hr, $mi, $sc);

# Generate content.opf
open my $CONTENT, ">", "$tmp/content.opf";
    print $CONTENT <<EOF;
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="uuid_id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">
    <dc:title>$metadata{title}</dc:title>
    <meta name="cover" content="cover"/>
    <dc:language>$metadata{lang}</dc:language>
    <dc:identifier id="uuid_id">urn:uuid:$metadata{uuid}</dc:identifier>
    <dc:creator opf:role="aut">Ponomar Technologies, Inc. (rebuild)</dc:creator>
    <dc:publisher>$metadata{publisher}</dc:publisher>
    <dc:date>$now</dc:date>
    <dc:description>$metadata{note}</dc:description>
  </metadata>
  <manifest>
    <item href='toc.ncx' id="ncx" media-type="application/x-dtbncx+xml"/>
    <item href='css/book.css' id='stylesheet' media-type='text/css'/>
    <item href='css/Triodion-Regular.otf' id='font' media-type='application/x-font-opentype'/>
EOF
    if ($haveBukvitsa) {
	print $CONTENT "    <item href='css/Indiction-Regular.otf' id='font2' media-type='application/x-font-opentype'/>\n"
    }
    print $CONTENT "    <item href='index.xhtml' id='ch0' media-type='application/xhtml+xml'/>\n";

    my @ids, my $n = 1;
    foreach my $chapter (keys %chapters) {
	my $id = "ch" . $n;
	push @ids, $id;
	print $CONTENT "    <item href='$chapter.xhtml' id='$id' media-type='application/xhtml+xml'/>\n";
	++$n;
    }

    my $cover;
    if (-f "$dirs/cover.png") {
	system "convert $dirs/cover.png $tmp/cover.jpg";
	$cover = "cover.jpg";
	print $CONTENT "    <item href='cover.jpg' id='cover' media-type='image/jpg'/>\n"
    } elsif (-f "$dirs/cover.jpg") {
	copy ("$dirs/cover.jpg", "$tmp/cover.jpg");
	$cover = "cover.jpg";
	print $CONTENT "    <item href='cover.jpg' id='cover' media-type='image/jpg'/>\n"
    }

    print $CONTENT <<EOF;
  </manifest>
  <spine toc="ncx">
    <itemref idref='ch0'/>
EOF
    for my $id (@ids) {
	print $CONTENT "    <itemref idref='$id'/>\n";
    }

    print $CONTENT <<EOF;
  </spine>
</package>
EOF

close $CONTENT;

# Generate toc
open my $TOC, ">", "$tmp/toc.ncx";
print $TOC <<EOF;
<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE ncx PUBLIC "-//NISO//DTD ncx 2005-1//EN" "http://www.daisy.org/z3986/2005/ncx-2005-1.dtd">
<ncx version="2005-1" xmlns="http://www.daisy.org/z3986/2005/ncx/">
  <head>
    <meta name="dtb:uid" content="urn:uuid:$metadata{uuid}"/>
    <meta name="dtb:depth" content="1"/>
    <meta name="dtb:totalPageCount" content="0"/>
    <meta name="dtb:maxPageNumber" content="0"/>
  </head>
  <docTitle>
    <text>$metadata{title}</text>
  </docTitle>
  <navMap>
EOF

my $nn = 0;
foreach my $chapter (keys %chapters) {
    print $TOC <<EOF;
    <navPoint id="ti$nn">
      <navLabel><text>$chapters{$chapter}</text></navLabel>
      <content src="$chapter.xhtml" />
    </navPoint>
EOF
    ++$nn
}
print $TOC <<EOF;
  </navMap>
</ncx>
EOF
close $TOC;

# Build EPUB file
my $epub = Archive::Zip->new();
$epub->addString("application/epub+zip", "mimetype");

$epub->addDirectory("META-INF");

my $container = <<EOF;
<?xml version="1.0" encoding="UTF-8" ?>
<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
   <rootfiles>
      <rootfile full-path="OPS/content.opf" media-type="application/oebps-package+xml"/>
   </rootfiles>
</container>
EOF

$epub->addString($container, "META-INF/container.xml");

$epub->addDirectory("OPS");
$epub->addDirectory("OPS/css");
$epub->addFile("css/book.css", "OPS/css/book.css");
$epub->addFile("css/Triodion-Regular.otf", "OPS/css/Triodion-Regular.otf");

if ($haveBukvitsa) {
    $epub->addFile("css/Indiction-Regular.otf", "OPS/css/Indiction-Regular.otf");
}

$epub->addFile("$tmp/content.opf", "OPS/content.opf");
$epub->addFile("$tmp/toc.ncx", "OPS/toc.ncx");

if ($cover) {
    $epub->addFile("$tmp/$cover", "OPS/$cover");
}

$epub->addFile("$tmp/index.xhtml", "OPS/index.xhtml");

foreach my $chapter (keys %chapters) {
    $epub->addFile("$tmp/$chapter.xhtml", "OPS/$chapter.xhtml");
}

$epub->writeToFileNamed($output . '.epub');

