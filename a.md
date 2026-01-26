# Sistema Integrado de Directorio y Autenticación FIS

**Autor:** Mateo Cumbal  
**Versión:** 2.0  
**Fecha:** Enero 2026

---

## Tabla de Contenidos

1. [Descripción General](#descripción-general)
2. [Características Implementadas](#características-implementadas)
3. [Arquitectura del Sistema](#arquitectura-del-sistema)
4. [Parámetros de Configuración](#parámetros-de-configuración)
5. [Estructura del Directorio (DIT)](#estructura-del-directorio-dit)
6. [Requisitos del Sistema](#requisitos-del-sistema)
7. [Configuración de Máquinas Virtuales](#configuración-de-máquinas-virtuales)
8. [Instalación y Despliegue](#instalación-y-despliegue)
9. [Verificación del Servidor](#verificación-del-servidor)
10. [Verificación del Cliente](#verificación-del-cliente)
11. [Troubleshooting](#troubleshooting)
12. [Seguridad](#seguridad)
13. [Logs y Monitoreo](#logs-y-monitoreo)
14. [Desinstalación y Limpieza](#desinstalación-y-limpieza)
15. [Referencias y RFCs](#referencias-y-rfcs)

---

## Descripción General

Este proyecto implementa una infraestructura completa de servicios de directorio y autenticación centralizada para la Facultad de Ingeniería de Sistemas (FIS) de la EPN. La solución integra cuatro servicios fundamentales que trabajan de manera coordinada para proporcionar autenticación unificada, resolución de nombres y sincronización temporal.

### Contexto

El sistema está diseñado para demostrar la integración de servicios empresariales de identidad en un entorno académico, permitiendo la gestión centralizada de usuarios, equipos y servicios a través de una infraestructura basada en estándares abiertos.

---

## Características Implementadas

### Servicios Principales

- **DNS (BIND9)**: Servidor de nombres autoritativo para el dominio `fis.epn.edu.ec`
  - Resolución directa e inversa
  - Registros A, PTR, CNAME, NS y SOA
  - Forwarders configurados (8.8.8.8, 1.1.1.1)

- **LDAP (OpenLDAP/slapd)**: Directorio centralizado de usuarios y recursos
  - Backend MDB (Memory-Mapped Database)
  - Estructura jerárquica (DIT) organizacional
  - Control de acceso basado en roles
  - Soporte para cuentas de servicio

- **Kerberos (MIT Kerberos 5)**: Sistema de autenticación segura
  - Single Sign-On (SSO)
  - Tickets con validez de 24h
  - Cifrado AES-256 y AES-128
  - Servidor KDC y Admin Server

- **NTP (Chrony)**: Sincronización temporal
  - Servidor NTP local (stratum 10)
  - Sincronización automática de clientes
  - Crítico para el funcionamiento de Kerberos

### Características Adicionales

- Scripts completamente automatizados
- Autodetección de red y configuración dinámica
- Configuración no interactiva (debconf)
- Validación automática post-instalación
- Soporte para múltiples clientes

---

## Arquitectura del Sistema

```
┌─────────────────────────────────────────────────────────────┐
│                    SERVIDOR FIS                              │
│  (server.fis.epn.edu.ec - IP: 192.168.X.Y)                  │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   BIND9      │  │   Chrony     │  │   Kerberos   │      │
│  │   DNS        │  │   NTP        │  │   KDC        │      │
│  │   :53        │  │   :123       │  │   :88, :749  │      │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘      │
│         │                 │                 │               │
│         └─────────────────┼─────────────────┘               │
│                           │                                 │
│                  ┌────────▼─────────┐                       │
│                  │   OpenLDAP       │                       │
│                  │   slapd          │                       │
│                  │   :389           │                       │
│                  └──────────────────┘                       │
│                                                              │
└────────────────────────┬─────────────────────────────────────┘
                         │
                         │ Red Local (Bridge/NAT+Host-only)
                         │
         ┌───────────────┼───────────────┐
         │               │               │
    ┌────▼────┐    ┌────▼────┐    ┌────▼────┐
    │Cliente 1│    │Cliente 2│    │Cliente N│
    │  LDAP   │    │  LDAP   │    │  LDAP   │
    │  NSS    │    │  NSS    │    │  NSS    │
    │  PAM    │    │  PAM    │    │  PAM    │
    │  Krb5   │    │  Krb5   │    │  Krb5   │
    └─────────┘    └─────────┘    └─────────┘
```

### Flujo de Autenticación

1. **Resolución DNS**: Cliente consulta `server.fis.epn.edu.ec` → Servidor DNS responde con IP
2. **Sincronización NTP**: Cliente sincroniza reloj con servidor (requisito para Kerberos)
3. **Solicitud Kerberos**: Usuario ejecuta `kinit mcumbal`
4. **Validación LDAP**: KDC verifica usuario en LDAP
5. **Emisión de Ticket**: KDC emite TGT (Ticket Granting Ticket)
6. **Acceso al Sistema**: PAM/NSS permite login con home directory automático

---

## Parámetros de Configuración

### Configuración por Defecto

| Parámetro            | Valor                                 | Descripción                         |
| -------------------- | ------------------------------------- | ----------------------------------- |
| **Dominio DNS**      | `fis.epn.edu.ec`                      | Dominio principal del sistema       |
| **Realm Kerberos**   | `FIS.EPN.EDU.EC`                      | Realm de autenticación (mayúsculas) |
| **Base DN LDAP**     | `dc=fis,dc=epn,dc=edu,dc=ec`          | Raíz del directorio LDAP            |
| **Contraseña Admin** | `FIS2025B`                            | Contraseña por defecto (¡CAMBIAR!)  |
| **Organización**     | `FIS`                                 | Nombre de la organización           |
| **Admin LDAP**       | `cn=admin,dc=fis,dc=epn,dc=edu,dc=ec` | DN del administrador                |
| **Zona Horaria**     | `America/Guayaquil`                   | Zona horaria Ecuador                |

### Puertos Utilizados

| Servicio       | Puerto | Protocolo | Descripción               |
| -------------- | ------ | --------- | ------------------------- |
| DNS            | 53     | TCP/UDP   | Consultas DNS             |
| NTP            | 123    | UDP       | Sincronización temporal   |
| LDAP           | 389    | TCP       | Consultas LDAP sin cifrar |
| Kerberos KDC   | 88     | TCP/UDP   | Autenticación Kerberos    |
| Kerberos Admin | 749    | TCP       | Administración Kerberos   |

---

## Estructura del Directorio (DIT)

### Esquema Jerárquico

```
dc=fis,dc=epn,dc=edu,dc=ec (BASE)
│
├── ou=People (Usuarios)
│   ├── ou=Estudiantes
│   │   ├── ou=Pregrado
│   │   │   ├── ou=Computacion
│   │   │   │   └── uid=mcumbal
│   │   │   ├── ou=Software
│   │   │   ├── ou=SistemasInfo
│   │   │   └── ou=CienciaDatosIA
│   │   └── ou=Postgrado
│   │       ├── ou=MSc_IA
│   │       └── ou=MSc_Ciberseguridad
│   ├── ou=Docentes
│   │   └── uid=emafla
│   ├── ou=Administrativos
│   └── ou=Tecnicos
│
├── ou=Groups (Grupos)
│   ├── cn=All_Estudiantes_Pregrado (GID: 5000)
│   ├── cn=All_Docentes (GID: 6000)
│   ├── cn=Admins_Sistema (GID: 7000)
│   └── cn=Acceso_ADA (GID: 8001)
│
├── ou=Devices (Equipos)
│   ├── ou=Servidores
│   ├── ou=Labs_Investigacion
│   │   ├── ou=ADA
│   │   └── ou=SmartLab
│   ├── ou=Labs_Docencia
│   │   └── ou=Lab_305
│   └── ou=Staff_PCs
│
└── ou=Services (Cuentas de Servicio)
    ├── uid=bind_moodle
    └── uid=bind_auth_wifi
```

### Usuarios de Prueba

| Usuario            | DN Completo                                                                                  | UID  | GID  | Tipo       | Contraseña |
| ------------------ | -------------------------------------------------------------------------------------------- | ---- | ---- | ---------- | ---------- |
| **mcumbal**        | `uid=mcumbal,ou=Computacion,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec` | 5001 | 5000 | Estudiante | FIS2025B   |
| **emafla**         | `uid=emafla,ou=Docentes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec`                                | 6001 | 6000 | Docente    | FIS2025B   |
| **bind_moodle**    | `uid=bind_moodle,ou=Services,dc=fis,dc=epn,dc=edu,dc=ec`                                     | -    | -    | Servicio   | FIS2025B   |
| **bind_auth_wifi** | `uid=bind_auth_wifi,ou=Services,dc=fis,dc=epn,dc=edu,dc=ec`                                  | -    | -    | Servicio   | FIS2025B   |

---

## Requisitos del Sistema

### Hardware Mínimo

#### Servidor

- **RAM**: 2 GB (recomendado 4 GB)
- **CPU**: 2 cores (recomendado 4 cores)
- **Disco**: 25 GB
- **Red**: Adaptador de red configurado

#### Cliente

- **RAM**: 1 GB (recomendado 2 GB)
- **CPU**: 1 core (recomendado 2 cores)
- **Disco**: 15 GB
- **Red**: Adaptador de red en la misma red que el servidor

### Software

- **Sistema Operativo**: Ubuntu Server 24.04 LTS
- **Virtualización**: VirtualBox 7.0 o superior
- **Acceso**: SSH o consola directa

---

## Configuración de Máquinas Virtuales

### Configuración Preferida

#### Servidor

```
Nombre VM: FIS-Server
Hostname: server
Usuario: fis
RAM: 2048 MB
CPUs: 4
Disco: 25 GB (dinámico)
Red: Ver opciones abajo
```

#### Cliente

```
Nombre VM: FIS-Client
Hostname: client
Usuario: user
RAM: 2048 MB
CPUs: 4
Disco: 25 GB (dinámico)
Red: Ver opciones abajo
```

### Opciones de Red en VirtualBox

#### Opción 1: Adaptador Puente (Recomendado)

**Ventajas:**

- Acceso directo a la red física
- IPs visibles desde otros equipos
- Ideal para pruebas reales

**Configuración:**

1. En VirtualBox: `Configuración → Red → Adaptador 1`
2. Conectado a: **Adaptador puente**
3. Nombre: Selecciona tu adaptador físico (ej: eth0, wlan0)

**Ejemplo de red:**

```
Red Física: 192.168.1.0/24
Servidor: 192.168.1.50
Cliente: 192.168.1.51 (asignado por DHCP o manual)
```

#### Opción 2: NAT + Red Solo-Anfitrión

**Ventajas:**

- Entorno aislado y controlado
- No depende de la red física
- Ideal para laboratorios

**Configuración paso a paso:**

1. **Crear Red Host-Only en VirtualBox:**

   ```
   Archivo → Herramientas → Administrador de redes
   → Crear nueva red Host-Only

   Configuración sugerida:
   - Nombre: vboxnet0
   - IPv4: 192.168.56.1
   - Máscara: 255.255.255.0
   - DHCP: Deshabilitado (configuraremos IPs estáticas)
   ```

2. **Configurar Servidor:**
   - Adaptador 1: NAT (para internet)
   - Adaptador 2: Red Host-Only (vboxnet0)
   - IP estática en adaptador 2: `192.168.56.10`

3. **Configurar Cliente:**
   - Adaptador 1: Red Host-Only (vboxnet0)
   - IP estática: `192.168.56.20`

4. **Configurar IP estática en Ubuntu (Netplan):**

   **En el Servidor (como usuario fis):**

   ```bash
   sudo nano /etc/netplan/01-netcfg.yaml
   ```

   ```yaml
   network:
     version: 2
     ethernets:
       enp0s3: # Adaptador NAT (internet)
         dhcp4: true
       enp0s8: # Adaptador Host-Only
         addresses:
           - 192.168.56.10/24
         dhcp4: false
   ```

   ```bash
   sudo netplan apply
   ```

   **En el Cliente (como usuario user):**

   ```bash
   sudo nano /etc/netplan/01-netcfg.yaml
   ```

   ```yaml
   network:
     version: 2
     ethernets:
       enp0s3: # Adaptador Host-Only
         addresses:
           - 192.168.56.20/24
         nameservers:
           addresses:
             - 192.168.56.10 # DNS del servidor
         dhcp4: false
   ```

   ```bash
   sudo netplan apply
   ```

**IMPORTANTE:** Al ejecutar el script del servidor, usa la IP del adaptador Host-Only (`192.168.56.10` en este ejemplo).

---

## Instalación y Despliegue

### Paso 1: Preparar el Servidor

1. **Instalar Ubuntu Server 24.04 en la VM**
   - Usuario recomendado: `fis`
   - Hostname: `server`

2. **Transferir el script al servidor**

   **Opción A: Descargar directamente**

   ```bash
   wget https://raw.githubusercontent.com/tu-repo/CumbalM-Proyecto2.sh
   ```

   **Opción B: Copiar desde host (con scp)**

   ```bash
   # Desde tu máquina host
   scp CumbalM-Proyecto2.sh fis@<IP-SERVIDOR>:~
   ```

   **Opción C: Pegar manualmente**

   ```bash
   nano CumbalM-Proyecto2.sh
   # Pegar el contenido del script
   # Guardar: Ctrl+O, Enter, Ctrl+X
   ```

3. **Dar permisos de ejecución**

   ```bash
   chmod +x CumbalM-Proyecto2.sh
   ```

4. **Ejecutar el script como root**

   ```bash
   sudo ./CumbalM-Proyecto2.sh
   ```

5. **Seguir las instrucciones interactivas**
   - Confirmar/modificar hostname (default: `server`)
   - **CRÍTICO**: Ingresar la IP correcta del servidor
     - Si usas Puente: IP de tu red (ej: 192.168.1.50)
     - Si usas Host-Only: IP configurada (ej: 192.168.56.10)
   - Confirmar contraseña (default: `FIS2025B`)

6. **Esperar la instalación**
   - Duración aproximada: 5-10 minutos
   - El script mostrará el progreso [1/10] hasta [10/10]

### Paso 2: Preparar el Cliente

1. **Instalar Ubuntu Server 24.04 en otra VM**
   - Usuario recomendado: `user`
   - Hostname: `client`

2. **Transferir el script del cliente**

   ```bash
   # Opción A: Descargar
   wget https://raw.githubusercontent.com/tu-repo/CumbalM-Cliente.sh

   # Opción B: Copiar desde host
   scp CumbalM-Cliente.sh user@<IP-CLIENTE>:~

   # Opción C: Pegar manualmente
   nano CumbalM-Cliente.sh
   ```

3. **Dar permisos y ejecutar**

   ```bash
   chmod +x CumbalM-Cliente.sh
   sudo ./CumbalM-Cliente.sh
   ```

4. **Ingresar la IP del servidor cuando se solicite**

   ```
   Ejemplo: 192.168.1.50 (Puente)
   o:       192.168.56.10 (Host-Only)
   ```

5. **Esperar la configuración**
   - Duración aproximada: 2-5 minutos
   - El script validará automáticamente DNS, NTP, LDAP y Kerberos

---

## Verificación del Servidor

### 1. Verificación de DNS (BIND9)

#### Comprobar que el servicio está activo

```bash
sudo systemctl status named
```

**Salida esperada:** `active (running)`

#### Resolver el nombre del servidor

```bash
nslookup server.fis.epn.edu.ec
# o
dig server.fis.epn.edu.ec
```

**Salida esperada:**

```
Server:     192.168.X.Y
Address:    192.168.X.Y#53

Name:   server.fis.epn.edu.ec
Address: 192.168.X.Y
```

#### Verificar resolución inversa

```bash
dig -x 192.168.X.Y
```

**Salida esperada:** Debe devolver `server.fis.epn.edu.ec`

#### Verificar registros CNAME

```bash
dig ldap.fis.epn.edu.ec
dig kerberos.fis.epn.edu.ec
```

**Salida esperada:** Ambos deben apuntar a `server.fis.epn.edu.ec`

#### Ver logs de DNS

```bash
sudo journalctl -u named -f
```

---

### 2. Verificación de NTP (Chrony)

#### Estado del servicio

```bash
sudo systemctl status chrony
```

#### Ver fuentes de tiempo

```bash
chronyc sources -v
```

**Salida esperada:** Debe mostrar servidores NTP públicos sincronizados

#### Verificar sincronización

```bash
chronyc tracking
```

**Salida esperada:** `Leap status: Normal`

#### Ver clientes conectados (desde servidor)

```bash
sudo chronyc clients
```

**Después de conectar clientes, deberían aparecer aquí**

---

### 3. Verificación de Kerberos

#### Estado de los servicios

```bash
sudo systemctl status krb5-kdc
sudo systemctl status krb5-admin-server
```

#### Listar principales en la base de datos

```bash
sudo kadmin.local
kadmin.local: listprincs
```

**Salida esperada:**

```
K/M@FIS.EPN.EDU.EC
emafla@FIS.EPN.EDU.EC
kadmin/admin@FIS.EPN.EDU.EC
kadmin/changepw@FIS.EPN.EDU.EC
kadmin/server.fis.epn.edu.ec@FIS.EPN.EDU.EC
krbtgt/FIS.EPN.EDU.EC@FIS.EPN.EDU.EC
mcumbal@FIS.EPN.EDU.EC
root/admin@FIS.EPN.EDU.EC
```

#### Obtener un ticket de prueba

```bash
kinit mcumbal
# Ingresar contraseña: FIS2025B
```

#### Verificar el ticket obtenido

```bash
klist
```

**Salida esperada:**

```
Ticket cache: FILE:/tmp/krb5cc_1000
Default principal: mcumbal@FIS.EPN.EDU.EC

Valid starting     Expires            Service principal
01/26/26 10:30:00  01/27/26 10:30:00  krbtgt/FIS.EPN.EDU.EC@FIS.EPN.EDU.EC
```

#### Destruir el ticket

```bash
kdestroy
```

#### Ver logs de Kerberos

```bash
sudo tail -f /var/log/krb5/kdc.log
sudo tail -f /var/log/krb5/kadmin.log
```

---

### 4. Verificación de LDAP

#### Estado del servicio

```bash
sudo systemctl status slapd
```

#### Buscar un usuario específico

```bash
ldapsearch -x -b "dc=fis,dc=epn,dc=edu,dc=ec" uid=mcumbal
```

**Salida esperada:**

```
# mcumbal, Computacion, Pregrado, Estudiantes, People, fis.epn.edu.ec
dn: uid=mcumbal,ou=Computacion,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
uid: mcumbal
cn: Mateo Cumbal
sn: Cumbal
givenName: Mateo
mail: mcumbal@fis.epn.edu.ec
uidNumber: 5001
gidNumber: 5000
homeDirectory: /home/mcumbal
loginShell: /bin/bash
```

#### Listar todos los usuarios

```bash
ldapsearch -x -b "ou=People,dc=fis,dc=epn,dc=edu,dc=ec" "(objectClass=posixAccount)" uid cn
```

#### Listar todos los grupos

```bash
ldapsearch -x -b "ou=Groups,dc=fis,dc=epn,dc=edu,dc=ec" "(objectClass=posixGroup)" cn gidNumber
```

#### Verificar estructura completa (DIT)

```bash
ldapsearch -x -b "dc=fis,dc=epn,dc=edu,dc=ec" -LLL dn
```

#### Búsqueda autenticada (como admin)

```bash
ldapsearch -x -D "cn=admin,dc=fis,dc=epn,dc=edu,dc=ec" -W \
  -b "dc=fis,dc=epn,dc=edu,dc=ec" "(objectClass=*)"
# Ingresar contraseña: FIS2025B
```

#### Ver estadísticas de LDAP

```bash
sudo ldapsearch -Y EXTERNAL -H ldapi:/// -b cn=Monitor
```

---

### 5. Prueba de Integración Completa (Servidor)

#### Verificar resolución de usuarios por NSS

```bash
getent passwd mcumbal
getent passwd emafla
```

**Salida esperada:**

```
mcumbal:x:5001:5000:Mateo Cumbal:/home/mcumbal:/bin/bash
emafla:x:6001:6000:Enrique Mafla:/home/emafla:/bin/bash
```

#### Verificar grupos

```bash
getent group All_Estudiantes_Pregrado
getent group All_Docentes
```

#### Prueba de login simulado (sin crear sesión)

```bash
su - mcumbal -c "whoami"
# Debe devolver: mcumbal
```

---

### Capturas de Pantalla Recomendadas (Servidor)

> **Nota:** Toma capturas de los siguientes comandos para documentar la instalación

1. `sudo systemctl status named` - Estado DNS
2. `dig server.fis.epn.edu.ec` - Resolución DNS
3. `chronyc sources` - Sincronización NTP
4. `sudo kadmin.local -q "listprincs"` - Principales Kerberos
5. `klist` (después de `kinit mcumbal`) - Ticket Kerberos
6. `ldapsearch -x -b "dc=fis,dc=epn,dc=edu,dc=ec" uid=mcumbal` - Usuario en LDAP
7. `getent passwd mcumbal` - Integración NSS

---

## Verificación del Cliente

### 1. Verificación de Conectividad Básica

#### Ping al servidor

```bash
ping -c 4 server.fis.epn.edu.ec
```

**Salida esperada:** 0% packet loss

#### Verificar resolución DNS

```bash
nslookup server.fis.epn.edu.ec
```

**Debe devolver la IP del servidor**

#### Verificar archivo resolv.conf

```bash
cat /etc/resolv.conf
```

**Debe contener:**

```
nameserver <IP-SERVIDOR>
nameserver 8.8.8.8
search fis.epn.edu.ec
```

---

### 2. Verificación de Sincronización NTP

#### Estado de Chrony

```bash
sudo systemctl status chrony
```

#### Verificar fuentes de tiempo

```bash
chronyc sources
```

**Salida esperada:** Debe mostrar el servidor como fuente

#### Verificar sincronización

```bash
chronyc tracking
```

**Debe indicar sincronización con el servidor**

---

### 3. Verificación de LDAP/NSS

#### Verificar servicio nslcd

```bash
sudo systemctl status nslcd
```

#### Buscar usuario en LDAP

```bash
getent passwd mcumbal
```

**Salida esperada:**

```
mcumbal:x:5001:5000:Mateo Cumbal:/home/mcumbal:/bin/bash
```

#### Listar todos los usuarios LDAP

```bash
getent passwd
```

**Debe incluir los usuarios del LDAP al final**

#### Buscar grupos

```bash
getent group All_Estudiantes_Pregrado
```

---

### 4. Verificación de Kerberos

#### Verificar configuración

```bash
cat /etc/krb5.conf
```

**Debe apuntar al servidor correcto**

#### Obtener un ticket

```bash
kinit mcumbal
# Contraseña: FIS2025B
```

#### Verificar el ticket

```bash
klist
```

**Salida esperada:**

```
Ticket cache: FILE:/tmp/krb5cc_1000
Default principal: mcumbal@FIS.EPN.EDU.EC

Valid starting     Expires            Service principal
01/26/26 14:30:00  01/27/26 14:30:00  krbtgt/FIS.EPN.EDU.EC@FIS.EPN.EDU.EC
```

---

### 5. Prueba de Login Completo

#### Cambiar a un usuario LDAP

```bash
su - mcumbal
# Ingresar contraseña: FIS2025B
```

**Lo que debe suceder:**

1. El sistema valida la contraseña contra Kerberos
2. Se crea automáticamente el directorio `/home/mcumbal`
3. Se inicia sesión como el usuario

#### Verificar identidad

```bash
whoami
# Debe devolver: mcumbal

id
# Debe mostrar UID 5001, GID 5000
```

#### Verificar home directory

```bash
pwd
# Debe estar en /home/mcumbal

ls -la
# Debe mostrar archivos del skeleton
```

#### Cerrar sesión

```bash
exit
```

---

### 6. Prueba con Otro Usuario

```bash
su - emafla
# Contraseña: FIS2025B

whoami
# Debe devolver: emafla

exit
```

---

### Capturas de Pantalla Recomendadas (Cliente)

> **Nota:** Toma capturas de los siguientes comandos

1. `ping server.fis.epn.edu.ec` - Conectividad
2. `nslookup server.fis.epn.edu.ec` - DNS
3. `chronyc sources` - NTP
4. `getent passwd mcumbal` - NSS/LDAP
5. `klist` (después de `kinit mcumbal`) - Kerberos
6. `su - mcumbal` + `whoami` + `pwd` - Login completo
7. `ls -la /home/mcumbal` - Home directory creado

---

## Troubleshooting

### Problemas Comunes en el Servidor

#### 1. DNS no resuelve el FQDN

**Síntomas:**

```bash
nslookup server.fis.epn.edu.ec
# Server can't find server.fis.epn.edu.ec: NXDOMAIN
```

**Diagnóstico:**

```bash
sudo systemctl status named
sudo named-checkconf
sudo named-checkzone fis.epn.edu.ec /etc/bind/db.fis.epn.edu.ec
sudo journalctl -u named -n 50
```

**Soluciones:**

- Verificar que BIND está corriendo: `sudo systemctl restart named`
- Revisar sintaxis de zona: `sudo named-checkzone fis.epn.edu.ec /etc/bind/db.fis.epn.edu.ec`
- Verificar que `/etc/resolv.conf` apunta al servidor mismo
- Revisar logs: `sudo journalctl -u named -f`

---

#### 2. Kerberos no emite tickets

**Síntomas:**

```bash
kinit mcumbal
# kinit: Clock skew too large while getting initial credentials
```

**Diagnóstico:**

```bash
# Verificar sincronización de tiempo
date
chronyc tracking

# Verificar logs
sudo tail -50 /var/log/krb5/kdc.log
```

**Soluciones:**

- **Clock skew**: Asegurar que NTP está sincronizado correctamente
  ```bash
  sudo systemctl restart chrony
  sudo chronyc makestep
  ```
- **Base de datos corrupta**: Recrear la base de datos Kerberos
  ```bash
  sudo systemctl stop krb5-kdc krb5-admin-server
  sudo kdb5_util destroy -f
  sudo kdb5_util create -s -r FIS.EPN.EDU.EC -P FIS2025B
  sudo systemctl start krb5-kdc krb5-admin-server
  ```
- **Principal no existe**: Verificar con `sudo kadmin.local -q "listprincs"`

---

#### 3. LDAP no responde

**Síntomas:**

```bash
ldapsearch -x -b "dc=fis,dc=epn,dc=edu,dc=ec" uid=mcumbal
# ldap_bind: Can't contact LDAP server (-1)
```

**Diagnóstico:**

```bash
sudo systemctl status slapd
sudo netstat -tulpn | grep 389
sudo slaptest -u
sudo journalctl -u slapd -n 50
```

**Soluciones:**

- Reiniciar servicio: `sudo systemctl restart slapd`
- Verificar configuración: `sudo slaptest -u`
- Revisar permisos: `sudo chown -R openldap:openldap /var/lib/ldap`
- Verificar puerto: `sudo ss -tlnp | grep 389`

---

#### 4. Error "No space left on device" durante instalación

**Diagnóstico:**

```bash
df -h
```

**Solución:**

```bash
# Limpiar paquetes antiguos
sudo apt-get clean
sudo apt-get autoremove

# Si es necesario, expandir el disco en VirtualBox
```

---

### Problemas Comunes en el Cliente

#### 1. Cliente no ve usuarios LDAP

**Síntomas:**

```bash
getent passwd mcumbal
# (No devuelve nada)
```

**Diagnóstico:**

```bash
sudo systemctl status nslcd
sudo journalctl -u nslcd -f
cat /etc/nslcd.conf
```

**Soluciones:**

- Verificar configuración de nslcd:
  ```bash
  cat /etc/nslcd.conf
  # Debe contener:
  # uri ldap://<IP-SERVIDOR>/
  # base dc=fis,dc=epn,dc=edu,dc=ec
  ```
- Reiniciar servicio: `sudo systemctl restart nslcd`
- Verificar conectividad LDAP:
  ```bash
  ldapsearch -x -H ldap://<IP-SERVIDOR> -b "dc=fis,dc=epn,dc=edu,dc=ec" uid=mcumbal
  ```
- Revisar NSS configuration:
  ```bash
  cat /etc/nsswitch.conf
  # passwd debe incluir: files systemd ldap
  # group debe incluir: files systemd ldap
  ```

---

#### 2. DNS no resuelve el servidor

**Síntomas:**

```bash
ping server.fis.epn.edu.ec
# ping: server.fis.epn.edu.ec: Name or service not known
```

**Diagnóstico:**

```bash
cat /etc/resolv.conf
nslookup server.fis.epn.edu.ec 8.8.8.8
```

**Soluciones:**

- Verificar `/etc/resolv.conf`:
  ```bash
  cat /etc/resolv.conf
  # Debe contener:
  # nameserver <IP-SERVIDOR>
  ```
- Si está bloqueado (chattr +i), desbloquear temporalmente:
  ```bash
  sudo chattr -i /etc/resolv.conf
  sudo nano /etc/resolv.conf
  # Agregar nameserver <IP-SERVIDOR>
  sudo chattr +i /etc/resolv.conf
  ```
- Verificar conectividad de red:
  ```bash
  ping <IP-SERVIDOR>
  ```

---

#### 3. Login lento o falla

**Síntomas:**

- El comando `su - mcumbal` tarda más de 30 segundos
- Error "Authentication failure"

**Diagnóstico:**

```bash
# Verificar PAM
sudo journalctl -u systemd-logind -f

# Intentar autenticación manual
ldapwhoami -x -D "uid=mcumbal,ou=Computacion,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec" -W
```

**Soluciones:**

- Verificar que Kerberos está configurado correctamente
- Asegurar sincronización NTP (clock skew)
- Revisar logs de autenticación:
  ```bash
  sudo tail -f /var/log/auth.log
  ```

---

#### 4. Home directory no se crea automáticamente

**Síntomas:**

```bash
su - mcumbal
# Could not chdir to home directory /home/mcumbal: No such file or directory
```

**Diagnóstico:**

```bash
grep pam_mkhomedir /etc/pam.d/common-session
```

**Solución:**

```bash
# Agregar o verificar línea en PAM
echo "session required pam_mkhomedir.so skel=/etc/skel umask=0077" | sudo tee -a /etc/pam.d/common-session

# Actualizar PAM
sudo pam-auth-update --enable mkhomedir

# Crear manualmente si es urgente
sudo mkdir -p /home/mcumbal
sudo chown mcumbal:All_Estudiantes_Pregrado /home/mcumbal
sudo chmod 700 /home/mcumbal
```

---

### Problemas de Red

#### Cliente y Servidor no se comunican

**Diagnóstico:**

```bash
# Desde cliente
ping <IP-SERVIDOR>

# Desde servidor
ping <IP-CLIENTE>

# Verificar rutas
ip route show
```

**Soluciones:**

**Si usas Adaptador Puente:**

- Verificar que ambas VMs están en el mismo segmento de red
- Desactivar firewall temporalmente para prueba:
  ```bash
  sudo ufw disable
  ```

**Si usas Host-Only:**

- Verificar que ambas VMs usan la misma red Host-Only (vboxnet0)
- Verificar IPs con `ip addr show`
- Aplicar configuración Netplan:
  ```bash
  sudo netplan apply
  ```

---

## Seguridad

### Consideraciones Importantes

⚠️ **ADVERTENCIA**: Este proyecto utiliza configuraciones por defecto para propósitos educativos. **NO** usar en producción sin cambios de seguridad.

### Contraseñas por Defecto

| Servicio            | Usuario/Principal                     | Contraseña | Descripción            |
| ------------------- | ------------------------------------- | ---------- | ---------------------- |
| LDAP Admin          | `cn=admin,dc=fis,dc=epn,dc=edu,dc=ec` | `FIS2025B` | Administrador LDAP     |
| Kerberos Admin      | `root/admin@FIS.EPN.EDU.EC`           | `FIS2025B` | Administrador Kerberos |
| Usuario Estudiante  | `mcumbal@FIS.EPN.EDU.EC`              | `FIS2025B` | Usuario de prueba      |
| Usuario Docente     | `emafla@FIS.EPN.EDU.EC`               | `FIS2025B` | Usuario de prueba      |
| Cuentas de Servicio | `bind_moodle`, `bind_auth_wifi`       | `FIS2025B` | Servicios externos     |

### Recomendaciones para Producción

#### 1. Cambiar Contraseñas

**LDAP Admin:**

```bash
# Generar nuevo hash
NEW_HASH=$(slappasswd -s "NuevaContraseñaSegura123!")

# Crear LDIF
cat > /tmp/change-admin-pwd.ldif <<EOF
dn: olcDatabase={1}mdb,cn=config
changetype: modify
replace: olcRootPW
olcRootPW: $NEW_HASH
EOF

# Aplicar cambio
sudo ldapmodify -Y EXTERNAL -H ldapi:/// -f /tmp/change-admin-pwd.ldif
```

**Kerberos Admin:**

```bash
sudo kadmin.local
kadmin.local: cpw root/admin@FIS.EPN.EDU.EC
# Ingresar nueva contraseña
```

**Usuarios:**

```bash
sudo kadmin.local
kadmin.local: cpw mcumbal@FIS.EPN.EDU.EC
kadmin.local: cpw emafla@FIS.EPN.EDU.EC
```

#### 2. Habilitar LDAPS (LDAP sobre TLS)

```bash
# Generar certificados
sudo apt-get install gnutls-bin ssl-cert

sudo certtool --generate-privkey --outfile /etc/ssl/private/ldap-key.pem
sudo certtool --generate-self-signed --load-privkey /etc/ssl/private/ldap-key.pem \
  --outfile /etc/ssl/certs/ldap-cert.pem

# Configurar LDAP para usar TLS
# (Requiere configuración adicional en slapd)
```

#### 3. Configurar Firewall

```bash
# Instalar UFW
sudo apt-get install ufw

# Permitir solo servicios necesarios
sudo ufw allow 22/tcp    # SSH
sudo ufw allow 53        # DNS
sudo ufw allow 88        # Kerberos
sudo ufw allow 123/udp   # NTP
sudo ufw allow 389/tcp   # LDAP
sudo ufw allow 636/tcp   # LDAPS
sudo ufw allow 749/tcp   # Kerberos Admin

# Activar firewall
sudo ufw enable
```

#### 4. Restringir Acceso SSH

```bash
sudo nano /etc/ssh/sshd_config

# Cambiar:
PermitRootLogin no
PasswordAuthentication no  # Usar solo llaves SSH
PubkeyAuthentication yes

sudo systemctl restart sshd
```

#### 5. Políticas de Contraseñas Kerberos

```bash
sudo kadmin.local
kadmin.local: add_policy -minlength 10 -minclasses 3 strong_policy
kadmin.local: modify_principal -policy strong_policy mcumbal@FIS.EPN.EDU.EC
```

### Vectores de Ataque a Considerar

1. **Contraseñas débiles**: Las contraseñas por defecto son conocidas
2. **Tráfico sin cifrar**: LDAP en texto plano (puerto 389)
3. **Clock skew attacks**: Manipulación del tiempo para tickets Kerberos
4. **DNS spoofing**: Sin DNSSEC, el DNS puede ser manipulado
5. **Man-in-the-middle**: Sin TLS, las credenciales viajan en claro

### Auditoría y Monitoreo

```bash
# Revisar intentos de autenticación fallidos
sudo grep "Failed" /var/log/auth.log

# Revisar accesos exitosos
sudo grep "Accepted" /var/log/auth.log

# Monitorear conexiones LDAP
sudo tcpdump -i any port 389 -n
```

---

## Logs y Monitoreo

### Ubicación de Logs

| Servicio            | Archivo de Log             | Comando de Visualización                |
| ------------------- | -------------------------- | --------------------------------------- |
| **DNS (BIND)**      | `/var/log/syslog`          | `sudo journalctl -u named -f`           |
| **NTP (Chrony)**    | `/var/log/chrony/`         | `sudo journalctl -u chrony -f`          |
| **Kerberos KDC**    | `/var/log/krb5/kdc.log`    | `sudo tail -f /var/log/krb5/kdc.log`    |
| **Kerberos Admin**  | `/var/log/krb5/kadmin.log` | `sudo tail -f /var/log/krb5/kadmin.log` |
| **LDAP (slapd)**    | `/var/log/syslog`          | `sudo journalctl -u slapd -f`           |
| **NSLCD (Cliente)** | `/var/log/syslog`          | `sudo journalctl -u nslcd -f`           |
| **Autenticación**   | `/var/log/auth.log`        | `sudo tail -f /var/log/auth.log`        |

### Comandos de Monitoreo en Tiempo Real

#### Ver todos los servicios principales

```bash
sudo systemctl status named slapd krb5-kdc krb5-admin-server chrony
```

#### Monitoreo de conexiones

```bash
# Ver conexiones LDAP
sudo netstat -tulpn | grep 389

# Ver conexiones Kerberos
sudo netstat -tulpn | grep 88

# Ver conexiones DNS
sudo netstat -tulpn | grep 53
```

#### Estadísticas de uso

**LDAP:**

```bash
sudo ldapsearch -Y EXTERNAL -H ldapi:/// -b cn=Monitor
```

**DNS:**

```bash
sudo rndc status
sudo rndc stats
cat /var/cache/bind/named.stats
```

**Kerberos:**

```bash
# Ver base de datos de principals
sudo kadmin.local -q "listprincs"
```

---

## Desinstalación y Limpieza

Si necesitas desinstalar completamente el sistema o empezar de cero:

### Script de Desinstalación Completa

Crea un archivo `cleanup.sh`:

```bash
#!/bin/bash

echo "=== INICIANDO DESINSTALACIÃ"N COMPLETA ==="
echo "ADVERTENCIA: Esto eliminará todos los datos y configuraciones"
read -p "¿Continuar? (escriba 'SI' para confirmar): " confirm

if [ "$confirm" != "SI" ]; then
    echo "Cancelado."
    exit 0
fi

# 1. Detener todos los servicios
echo "[1/7] Deteniendo servicios..."
sudo systemctl stop bind9 named slapd krb5-kdc krb5-admin-server chrony nslcd nscd 2>/dev/null
sudo systemctl disable bind9 named slapd krb5-kdc krb5-admin-server chrony nslcd nscd 2>/dev/null

# 2. Matar procesos persistentes
echo "[2/7] Eliminando procesos residuales..."
sudo killall -9 slapd named chrony nslcd nscd 2>/dev/null

# 3. Eliminar datos y configuraciones
echo "[3/7] Eliminando datos..."
sudo rm -rf /var/lib/ldap/*
sudo rm -rf /etc/ldap/slapd.d/*
sudo rm -rf /var/lib/krb5kdc/*
sudo rm -rf /etc/krb5kdc/*
sudo rm -rf /etc/bind/db.*
sudo rm -rf /var/cache/bind/*
sudo rm -rf /var/log/krb5/*

# 4. Eliminar archivos de configuración
echo "[4/7] Eliminando configuraciones..."
sudo rm -f /etc/krb5.conf
sudo rm -f /etc/krb5.keytab
sudo rm -f /etc/nslcd.conf
sudo rm -f /etc/bind/named.conf.local
sudo rm -f /etc/bind/named.conf.options

# 5. Desinstalar paquetes
echo "[5/7] Desinstalando paquetes..."
sudo apt-get purge -y \
    bind9 bind9utils bind9-doc \
    chrony \
    krb5-kdc krb5-admin-server krb5-user \
    slapd ldap-utils \
    libnss-ldapd libpam-ldapd nslcd nscd \
    dnsutils

# 6. Limpiar dependencias
echo "[6/7] Limpiando dependencias..."
sudo apt-get autoremove -y
sudo apt-get autoclean
sudo apt-get clean

# 7. Restaurar configuraciones de red
echo "[7/7] Restaurando configuraciones de red..."
sudo chattr -i /etc/resolv.conf 2>/dev/null
sudo rm -f /etc/resolv.conf
sudo ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
sudo systemctl enable systemd-resolved 2>/dev/null
sudo systemctl start systemd-resolved 2>/dev/null

echo ""
echo "=== DESINSTALACIÃ"N COMPLETADA ==="
echo "El sistema ha sido restaurado a su estado original."
echo "Se recomienda reiniciar el sistema:"
echo "  sudo reboot"
```

### Uso del Script de Limpieza

```bash
# En el servidor o cliente
chmod +x cleanup.sh
sudo ./cleanup.sh
```

### Limpieza Manual (Alternativa)

Si prefieres hacerlo paso a paso:

```bash
# 1. Detener servicios
sudo systemctl stop bind9 slapd krb5-kdc krb5-admin-server chrony nslcd

# 2. Desinstalar paquetes
sudo apt-get purge -y bind9 slapd krb5-kdc krb5-admin-server krb5-user \
  libnss-ldapd libpam-ldapd nslcd chrony

# 3. Eliminar datos
sudo rm -rf /var/lib/ldap /var/lib/krb5kdc /etc/krb5kdc /etc/bind/db.*

# 4. Limpiar
sudo apt-get autoremove -y
sudo apt-get clean

# 5. Reiniciar
sudo reboot
```

### Verificar Limpieza Completa

```bash
# No deben devolver nada activo
sudo systemctl status bind9
sudo systemctl status slapd
sudo systemctl status krb5-kdc

# No deben existir estos directorios
ls /var/lib/ldap
ls /var/lib/krb5kdc

# Paquetes no deben estar instalados
dpkg -l | grep bind9
dpkg -l | grep slapd
dpkg -l | grep krb5
```

---

## Referencias y RFCs

### RFCs Implementados

#### DNS (BIND9)

- **RFC 1034** - Domain Names - Concepts and Facilities
- **RFC 1035** - Domain Names - Implementation and Specification
- **RFC 2782** - DNS SRV Records
- **RFC 3596** - DNS Extensions for IPv6

#### LDAP (OpenLDAP)

- **RFC 4510** - Lightweight Directory Access Protocol (LDAP): Technical Specification Road Map
- **RFC 4511** - LDAP: The Protocol
- **RFC 4512** - LDAP: Directory Information Models
- **RFC 4513** - LDAP: Authentication Methods and Security Mechanisms
- **RFC 4514** - LDAP: String Representation of Distinguished Names
- **RFC 4515** - LDAP: String Representation of Search Filters
- **RFC 4516** - LDAP: Uniform Resource Locator
- **RFC 4517** - LDAP: Syntaxes and Matching Rules
- **RFC 4518** - LDAP: Internationalized String Preparation
- **RFC 4519** - LDAP: Schema for User Applications
- **RFC 2307** - An Approach for Using LDAP as a Network Information Service

#### Kerberos

- **RFC 4120** - The Kerberos Network Authentication Service (V5)
- **RFC 4121** - The Kerberos Version 5 Generic Security Service Application Program Interface (GSS-API) Mechanism
- **RFC 3961** - Encryption and Checksum Specifications for Kerberos 5
- **RFC 3962** - Advanced Encryption Standard (AES) Encryption for Kerberos 5
- **RFC 6113** - A Generalized Framework for Kerberos Pre-Authentication

#### NTP (Chrony)

- **RFC 5905** - Network Time Protocol Version 4: Protocol and Algorithms Specification
- **RFC 5906** - Network Time Protocol Version 4: Autokey Specification
- **RFC 5907** - Definitions of Managed Objects for NTPv4
- **RFC 5908** - NTP Server Option for DHCPv6

### Documentación Oficial

#### BIND9

- Documentación oficial: https://bind9.readthedocs.io/
- ISC BIND: https://www.isc.org/bind/

#### OpenLDAP

- Documentación oficial: https://www.openldap.org/doc/
- Admin Guide: https://www.openldap.org/doc/admin26/

#### MIT Kerberos

- Documentación oficial: https://web.mit.edu/kerberos/krb5-latest/doc/
- Admin Guide: https://web.mit.edu/kerberos/krb5-latest/doc/admin/

#### Chrony

- Documentación oficial: https://chrony.tuxfamily.org/documentation.html

#### PAM/NSS

- Linux-PAM Documentation: http://www.linux-pam.org/Linux-PAM-html/
- NSS Configuration: man nsswitch.conf

### Libros y Recursos Adicionales

- **LDAP System Administration** - Gerald Carter (O'Reilly)
- **Kerberos: The Definitive Guide** - Jason Garman (O'Reilly)
- **DNS and BIND** - Cricket Liu, Paul Albitz (O'Reilly)
- **The Practice of System and Network Administration** - Limoncelli, Hogan, Chalup

### Estándares de Seguridad

- **NIST SP 800-63B** - Digital Identity Guidelines: Authentication and Lifecycle Management
- **CIS Ubuntu 24.04 Benchmark** - Center for Internet Security

---

## Notas Finales

### Compatibilidad

Este proyecto ha sido probado en:

- Ubuntu Server 24.04 LTS
- VirtualBox 7.0+
- Redes: Adaptador Puente y NAT + Host-Only

### Limitaciones Conocidas

1. **Solo soporta IPv4**: No incluye configuración IPv6
2. **Sin alta disponibilidad**: Servidor único (SPOF)
3. **Sin replicación LDAP**: No hay servidores secundarios
4. **Contraseñas en texto plano**: En los scripts (solo para demo)
5. **Sin cifrado TLS**: LDAP sin LDAPS configurado

### Trabajo Futuro

Posibles mejoras y extensiones:

- Implementar LDAPS (LDAP sobre TLS/SSL)
- Configurar replicación LDAP (Multi-Master)
- Integrar con Moodle para autenticación educativa
- Implementar FreeRADIUS para autenticación WiFi empresarial
- Agregar monitoreo con Prometheus/Grafana
- Implementar políticas de contraseña más estrictas
- Configurar backups automáticos de LDAP/Kerberos

### Contacto y Contribuciones

**Autor:** Mateo Cumbal  
**Proyecto:** Sistema Integrado FIS - Directorio y Autenticación  
**Versión:** 2.0 (Enero 2026)

Para reportar issues o sugerir mejoras, por favor documenta:

1. Sistema operativo y versión
2. Configuración de red utilizada
3. Logs relevantes
4. Pasos para reproducir el problema

---

## Licencia

Este proyecto es de código abierto y se proporciona "tal cual" para propósitos educativos.

---

**Última actualización:** Enero 26, 2026  
**Versión del documento:** 1.0
