# A TLS 1.3 server on Beryl for check_bottle_cpu_baseline.rb. It stands in for
# api.osv.dev so that `minecart audit`, run under a baseline-CPU emulator, makes a real
# TLS 1.3 handshake through the bottle's own Beryl code.
#
# It offers only the P-256 group, so the client's first ClientHello (an X25519 key share)
# gets a HelloRetryRequest and the client then computes a P-256 key share and shared
# secret. With a P-256 ECDSA certificate signed by an RSA CA, the client also verifies an
# ECDSA and an RSA signature. Those paths run Beryl's curve and RSA arithmetic,
# including the AVX2 table select and the AVX-512 IFMA multiplication, which must take
# their portable paths on a CPU without those extensions. It answers every request with an OSV
# batch reply that lists no vulnerability, and prints one line per request.
#
# usage: tls_probe_server CERTIFICATE_CHAIN_PEM PRIVATE_KEY_PEM PORT
require "http/server"
require "http/server/tls"
require "json"

certificate_chain_path, private_key_path, port = ARGV
abort "usage: tls_probe_server CERTIFICATE_CHAIN_PEM PRIVATE_KEY_PEM PORT" unless certificate_chain_path && private_key_path && port

context = HTTP::Server::TLSServerContext.new
context.certificate_chain = certificate_chain_path
context.private_key = private_key_path
context.list_of_groups = [Crystal::Beryl::TLS::NamedGroup::Secp256r1]

server = HTTP::Server.new do |http_context|
  request = http_context.request
  body = request.body.try(&.gets_to_end) || ""
  purl_count = body.scan(/"purl"/).size
  STDOUT.puts "tls-probe: answered #{request.method} #{request.path} for #{purl_count} package(s)"
  STDOUT.flush
  http_context.response.content_type = "application/json"
  http_context.response.print({"results" => Array.new(purl_count) { {"vulns" => [] of String} }}.to_json)
end
address = server.bind_tls("127.0.0.1", port.to_i, context)
STDOUT.puts "tls-probe: listening on #{address}"
STDOUT.flush
server.listen
