# Manual de despliegue · Nginx Proxy Manager y los servicios que publica (osTicket, Uptime Kuma y portal)

> **Dominios actualizados (noviembre de 2026).** Este despliegue se hizo con los dominios de la práctica, que son los que aparecen en los ficheros y en el manual. Ahora está publicado en el dominio de mi empresa, **ereborsystems.com** (Erebor Systems):
>
> - `practica8asir.es` → https://infra.ereborsystems.com
> - `npm.practica8asir.es` → https://npm.infra.ereborsystems.com
> - `ukuma.practica8asir.es` → https://ukuma.infra.ereborsystems.com
> - `osticket.practica8asir.es` → https://osticket.infra.ereborsystems.com


Este manual explica cómo se ha montado la infraestructura dockerizada del ejercicio 12: qué hace cada fichero, en qué orden se despliega y por qué se hace así. Se puede repetir desde cero en un servidor con Docker.

**Índice**

1. [Conceptos en dos minutos](#1-conceptos-en-dos-minutos)
2. [Requisitos](#2-requisitos)
3. [Paso 1: red compartida y carpetas](#3-paso-1-red-compartida-y-carpetas)
4. [Paso 2: registros DNS](#4-paso-2-registros-dns)
5. [Paso 3: Nginx Proxy Manager](#5-paso-3-nginx-proxy-manager)
6. [Paso 4: Uptime Kuma](#6-paso-4-uptime-kuma)
7. [Paso 5: osTicket con MariaDB](#7-paso-5-osticket-con-mariadb)
8. [Paso 6: el portal](#8-paso-6-el-portal)
9. [Paso 7: los proxy hosts en NPM](#9-paso-7-los-proxy-hosts-en-npm)
10. [Mantenimiento: reiniciar sin tirar los demás](#10-mantenimiento-reiniciar-sin-tirar-los-demás)
11. [⚠️ Avisos: errores habituales](#11-️-avisos-errores-que-me-encontré)

---

## 1. Conceptos en dos minutos

- **Contenedor:** un programa empaquetado con todo lo que necesita, aislado del resto.
- **Docker Compose:** describe en un fichero YAML qué contenedores, redes y volúmenes hay, y los crea con un solo comando (`docker compose up -d`).
- **Stack:** cada carpeta con su `docker-compose.yml`. Aquí hay uno por servicio, así que se pueden parar, actualizar o reiniciar por separado.
- **Proxy inverso:** el único programa que recibe las visitas de Internet. Mira qué dominio se ha pedido y reenvía la petición al contenedor que toca. Aquí es **Nginx Proxy Manager**, que además gestiona los certificados HTTPS desde un panel web.
- **Red de Docker:** dentro de una misma red, los contenedores se encuentran **por su nombre** (`osticket`, `uptime-kuma`...). Por eso NPM puede reenviar a `http://osticket:8080` sin conocer ninguna IP.

## 2. Requisitos

- Un VPS Linux con **Docker** y el plugin **Docker Compose**.
- Un dominio (aquí `practica8asir.es`) con acceso a su zona DNS.
- El 80 y el 443 libres en el servidor: si hay un nginx o un Apache nativos escuchando ahí, hay que pararlos primero.

## 3. Paso 1: red compartida y carpetas

```bash
bash scripts/red-proxy.sh
```

| Comando | Para qué |
|---|---|
| `docker network create proxy` | Crea la red **`proxy`**, que comparten NPM y todos los servicios publicados. En cada compose aparece como `external: true`: Compose no la crea ni la borra, solo se conecta a ella. |
| `mkdir -p ~/stacks/{proxy,uptime-kuma,osticket,portal/html}` | Una carpeta por stack. Ahí se copia cada `docker-compose.yml`. |

## 4. Paso 2: registros DNS

En la zona DNS del dominio, registros **A** hacia la IP pública del VPS para `@` (la raíz), `npm`, `ukuma` y `osticket`, y `www` como **CNAME** de la raíz. Se comprueban con:

```bash
nslookup osticket.practica8asir.es 8.8.8.8
```

Hay que crearlos **antes** de pedir los certificados: Let's Encrypt comprueba que cada nombre apunta al servidor y, si falla varias veces, bloquea los intentos durante un rato.

## 5. Paso 3: Nginx Proxy Manager

`proxy/docker-compose.yml`:

| Elemento | Explicación |
|---|---|
| `image: jc21/nginx-proxy-manager:2.16.0` | Versión fija, para que una actualización no cambie nada sin querer. |
| `ports: "80:80"` y `"443:443"` | Los únicos puertos que se publican en todo el servidor: la entrada web. El 80 también sirve para validar los certificados. |
| `ports: "127.0.0.1:81:81"` | El panel de administración, **solo en local**: desde Internet no se ve. |
| `./data` y `./letsencrypt` | Carpetas en el VPS donde NPM guarda su configuración y los certificados, para no perderlos al recrear el contenedor. |
| `extra_hosts: host.docker.internal:host-gateway` | Permite al contenedor llegar a servicios del propio VPS, fuera de Docker. |
| `networks: proxy` | Para ver a los demás contenedores por su nombre. |

```bash
cd ~/stacks/proxy && docker compose up -d
```

Para entrar al panel por primera vez, se abre un **túnel SSH** desde el equipo propio y se navega a `http://localhost:8181`:

```bash
ssh -L 8181:127.0.0.1:81 usuario@servidor
```

Al entrar, NPM obliga a cambiar el usuario y la contraseña por defecto. Más adelante el propio panel se publica en `npm.practica8asir.es` con su certificado (paso 7). El túnel sigue siendo la forma de entrar si alguna vez se desactiva ese proxy host por error.

## 6. Paso 4: Uptime Kuma

`uptime-kuma/docker-compose.yml`: imagen `louislam/uptime-kuma:2`, datos en `./data` y conectado a la red `proxy`, **sin puertos publicados**.

```bash
cd ~/stacks/uptime-kuma && docker compose up -d
```

Una vez publicado, en la primera visita se crea el usuario administrador. Después se añaden los **monitores** (uno por servicio, de tipo HTTP(s), con la URL pública de cada uno). Así Uptime Kuma avisa si alguno deja de responder.

## 7. Paso 5: osTicket con MariaDB

### 7.1. El `docker-compose.yml`

| Elemento | Explicación |
|---|---|
| `osticket` (`hlhd/osticket`) | La aplicación. Atiende en el puerto **8080** dentro del contenedor. |
| `DB_HOST: osticket-db` | Se conecta a la base de datos por su nombre de servicio. |
| `INSTALL_*` / `ADMIN_*` | Hacen la instalación automática la primera vez: nombre del sistema de soporte, correo y cuenta de administrador. Los datos sensibles vienen del `.env`. |
| `INSTALL_SECRET` | Clave interna de osTicket para cifrar. Se genera aleatoria. |
| `TRUSTED_PROXIES: 172.16.0.0/12` | Le dice a osTicket que se fíe de las cabeceras que pone NPM (su IP está en ese rango privado de Docker). Así registra la IP real de cada visitante y sabe que la conexión es HTTPS. |
| `depends_on: service_healthy` | osTicket espera a que MariaDB esté lista de verdad. |
| `osticket-db` (`mariadb:11`) | La base de datos, con sus datos en `./db`. |
| `healthcheck` | Comprueba que MariaDB acepta conexiones y que InnoDB está inicializado. |
| Red `backend` con `internal: true` | Red privada entre osTicket y su base de datos, **sin salida a Internet**. MariaDB no está en la red `proxy`, así que ni NPM puede verla. |

### 7.2. Las contraseñas: `.env`

Las contraseñas nunca se escriben en el compose ni se suben a GitHub (el `.env` está en `.gitignore`). Se generan con el script:

```bash
cd ~/stacks/osticket && bash crear-env.sh
```

1. Genera `DB_PASS`, `DB_ROOT_PASS` e `INSTALL_SECRET` aleatorias con `openssl rand`.
2. Pide el usuario, el correo y la contraseña del administrador. La contraseña se escribe sin que se vea (`read -s`).
3. Deja el `.env` con permisos `600` (solo root lo lee).
4. Valida el compose con `docker compose config --quiet` y arranca el stack.

`.env.example` muestra qué variables hacen falta, sin valores reales.

### 7.3. `npm-advanced.conf`

osTicket tiene dos partes: la de clientes (`/`) y el panel de los agentes (`/scp/`). Esta configuración se pega en la pestaña **Advanced** del proxy host de osTicket en NPM, y hace que quien entre en la raíz vaya directo al panel:

```nginx
location = / {
    return 302 /scp/;
}
```

`location = /` solo afecta a la raíz exacta, y `302` es una redirección temporal.

## 8. Paso 6: el portal

`portal/docker-compose.yml`: un `nginx:alpine` (un nginx muy ligero) que sirve la carpeta `./html` en **solo lectura** (`:ro`). El portal es una página estática con enlaces a cada servicio.

```bash
cd ~/stacks/portal && docker compose up -d
```

## 9. Paso 7: los proxy hosts en NPM

En **Hosts → Proxy Hosts → Add Proxy Host** se crea uno por servicio. Todos llevan certificado de Let's Encrypt, *Force SSL* y *HTTP/2* en la pestaña SSL:

| Dominio | Forward (scheme://host:puerto) | Opciones |
|---|---|---|
| `npm.practica8asir.es` | `http://npm:81` | Block Common Exploits, Websockets |
| `ukuma.practica8asir.es` | `http://uptime-kuma:3001` | Websockets (obligatorio para Kuma) |
| `osticket.practica8asir.es` | `http://osticket:8080` | Advanced: `npm-advanced.conf` |
| `practica8asir.es`, `www.practica8asir.es` | `http://portal:80` | |

Con el dominio actual, los mismos proxy hosts se llaman `infra.ereborsystems.com` (portal) y `npm.infra.`, `ukuma.infra.` y `osticket.infra.ereborsystems.com`; el destino y las opciones no cambian.

- **Forward Hostname** es el nombre del contenedor: NPM lo resuelve por la red `proxy`.
- **Websockets** hace falta en las aplicaciones que actualizan la página en directo (Uptime Kuma y el propio panel de NPM).
- Al guardar, NPM pide el certificado, genera la configuración y recarga su nginx **sin cortar** los demás sitios.

## 10. Mantenimiento: reiniciar sin tirar los demás

Cada stack es independiente; lo único compartido es NPM, que es la puerta de todos.

| Comando (dentro de la carpeta del stack) | Qué afecta |
|---|---|
| `docker compose restart osticket` | Solo el contenedor de osTicket |
| `docker compose restart` | Solo ese stack (osTicket y su base de datos) |
| `docker compose up -d` | Recrea solo los servicios cuyo compose ha cambiado |
| `docker compose pull && docker compose up -d` | Actualiza la imagen y recrea ese stack |
| `docker exec npm nginx -s reload` | Recarga NPM sin cortar ninguna web |
| `docker compose restart` en `~/stacks/proxy` | Corta **todas** las webs unos segundos: solo si NPM se ha bloqueado |

Para ver el estado: `docker compose ps` (el stack actual) o `docker ps --format 'table {{.Names}}\t{{.Status}}'` (todo el servidor).

## 11. ⚠️ Avisos: errores que me encontré

Esta sección reúne, aparte del manual, los errores que me encontré durante el despliegue. Cada aviso dice qué se ve, por qué pasa y cómo se soluciona, para reconocerlo rápido si vuelve a salir.

> [!WARNING]
> ***Internal Error* al pedir el certificado en NPM**
>
> **Causa y solución:** El registro DNS aún no existe o no apunta al VPS. Comprobarlo con `nslookup` y repetir.

> [!WARNING]
> **`ERR_SSL_UNRECOGNIZED_NAME_ALERT`**
>
> **Causa y solución:** El DNS ya funciona, pero ese dominio aún no tiene certificado en NPM.

> [!WARNING]
> **`502 Bad Gateway`**
>
> **Causa y solución:** El contenedor de destino está parado, o no está en la red `proxy`, o el puerto del Forward es incorrecto.

> [!WARNING]
> **Proxy host en rojo (*Offline*) en NPM**
>
> **Causa y solución:** NPM no encuentra el contenedor de destino: comprobar `docker ps -a` y arrancarlo.

> [!WARNING]
> **osTicket se queda esperando**
>
> **Causa y solución:** MariaDB no ha pasado su `healthcheck`: ver `docker compose logs osticket-db`.

> [!WARNING]
> **No se puede entrar al panel de NPM**
>
> **Causa y solución:** Usar el túnel SSH del paso 3 y reactivar el proxy host desde ahí.

> [!WARNING]
> **403 Forbidden en el portal**
>
> **Por qué pasa:** al copiar los ficheros desde Windows con `scp`, la carpeta puede llegar con permisos que el usuario de nginx no puede leer.
>
> **Solución:** `chmod -R a+rX ~/stacks/portal/html`.

---

Autor: **Alejandro Padilla Acedo** · 2º ASIR · IES Politécnico Jesús Marín · 2026/2027
