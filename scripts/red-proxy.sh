#!/bin/bash
# Ejercicio 12 - Red compartida por el proxy y los servicios publicados
docker network create proxy
mkdir -p ~/stacks/{proxy,uptime-kuma,osticket,portal/html}
