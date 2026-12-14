# =============================================================================
# Shadow_Web — SLD DNS Image
# =============================================================================
# One image for ALL SLD servers (example.x, shop.web, store.shop, ...).
# Run multiple containers with different Corefile/zone mounts:
#
#   podman run -d --name ns-example-x --ip 10.89.10.80 \
#     -v ./dns/sld/example-x/Corefile:/etc/coredns/Corefile:ro \
#     -v ./dns/sld/example-x/zone:/etc/coredns/zone:ro \
#     shadowweb/sld:latest -conf /etc/coredns/Corefile
# =============================================================================

FROM docker.io/coredns/coredns:latest

LABEL org.shadowweb.role="sld-dns"
LABEL org.shadowweb.description="SLD DNS server - run for any second-level domain"
LABEL org.opencontainers.image.source="https://github.com/gt-ayush/Shadow_Web"

EXPOSE 53/tcp 53/udp

CMD ["-conf", "/etc/coredns/Corefile"]
