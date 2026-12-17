use strict;
use warnings;
use Test::More;
use Test::Nginx;

my $t = Test::Nginx->new()->plan(2);
my $dir = $t->testdir();
system('openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes',
    '-subj', '/CN=localhost', '-days', '1', '-keyout', "$dir/test.key",
    '-out', "$dir/test.crt") == 0 or BAIL_OUT('cannot create test certificate');

$t->write_file_expand('nginx.conf', <<'CONF');
%%TEST_GLOBALS%%
daemon off;
events {}
http {
    %%TEST_GLOBALS_HTTP%%
    server {
        listen 127.0.0.1:8080 ssl;
        ssl_protocols TLSv1.3;
        ssl_certificate test.crt;
        ssl_certificate_key test.key;
        location / { return 200 "$ssl_protocol $connection_requests\n"; }
    }
}
CONF

$t->run();
my $url = 'https://127.0.0.1:' . port(8080) . '/';
open my $curl, '-|', 'curl', '--silent', '--show-error', '--fail', '--insecure',
    '--noproxy', '*', '--max-time', '10', '--http1.1', '--tlsv1.3', $url, $url
    or die "curl: $!";
my @responses = <$curl>;
ok(close($curl), 'both requests completed');
is_deeply(\@responses, ["TLSv1.3 1\n", "TLSv1.3 2\n"],
    'second request reused the TLS 1.3 connection');
