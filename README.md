# p12-nginx-proxy-manager · Infraestructura dockerizada detrás de Nginx Proxy Manager

El centro de esta infraestructura es **Nginx Proxy Manager** (NPM): un proxy inverso con panel web que es la única puerta de entrada del servidor y gestiona los certificados HTTPS de todos los servicios. Detrás de él, cada servicio es un stack de **Docker Compose**. Es el ejercicio 12 de la Práctica 12 de 2º ASIR (*SRI & SAD, qué bonita unión*).

| Servicio | Qué es | URL |
|---|---|---|
| **osTicket** + MariaDB | Gestión de incidencias (tickets de soporte) | https://osticket.practica8asir.es |
| **Uptime Kuma** | Monitorización: avisa si algún servicio se cae | https://ukuma.practica8asir.es |
| **Portal** | Página de inicio con enlaces a los servicios | https://practica8asir.es |
| **Nginx Proxy Manager** | Proxy inverso y certificados de Let's Encrypt | https://npm.practica8asir.es |

**Manual paso a paso:** [MANUAL.md](MANUAL.md)

## Estructura

Cada servicio es un **stack** independiente: su propia carpeta con su `docker-compose.yml`. En el servidor viven en `~/stacks/`.

```
p12-nginx-proxy-manager/
├── proxy/docker-compose.yml          Nginx Proxy Manager (única entrada: 80 y 443)
├── osticket/
│   ├── docker-compose.yml            osTicket + MariaDB
│   ├── .env.example                  Plantilla de contraseñas
│   ├── crear-env.sh                  Genera el .env con contraseñas aleatorias
│   └── npm-advanced.conf             Configuración extra para su proxy host en NPM
├── uptime-kuma/docker-compose.yml    Uptime Kuma
├── portal/
│   ├── docker-compose.yml            nginx:alpine sirviendo una página estática
│   └── html/index.html               El portal
└── scripts/
    ├── red-proxy.sh                  Crea la red compartida y las carpetas
    └── proxy-hosts.txt               Resumen de los proxy hosts y registros DNS
```

## Arquitectura

```
Internet ─80/443─> [ npm ] ──red "proxy"──> [ osticket ] ──red "backend" (interna)──> [ osticket-db ]
                     │                 └──> [ uptime-kuma ]
                     │                 └──> [ portal ]
             panel 81 solo en 127.0.0.1 (túnel SSH)
```

Ningún servicio publica puertos en el VPS salvo NPM. La base de datos de osTicket está en una red interna sin salida a Internet.

Autor: **Alejandro Padilla Acedo** · 2º ASIR · IES Politécnico Jesús Marín · 2026/2027
