# Servicio Integrado de Directorio y Autenticación (FIS-EPN)

**Autor:** Mateo Cumbal

**Materia:** Computación Distribuida

**Institución:** Facultad de Ingeniería de Sistemas - EPN

**Sistema Operativo Base:** Ubuntu Server 24.04 LTS

---

## 📑 Tabla de Contenidos

1. [Descripción del Proyecto](https://www.google.com/search?q=%23descripci%C3%B3n-del-proyecto)
2. [Arquitectura del Sistema](https://www.google.com/search?q=%23arquitectura-del-sistema)
3. [Entorno de Virtualización](https://www.google.com/search?q=%23entorno-de-virtualizaci%C3%B3n)
4. [Esquema de Directorio (DIT)](https://www.google.com/search?q=%23esquema-de-directorio-dit)
5. [Parámetros de Configuración](https://www.google.com/search?q=%23par%C3%A1metros-de-configuraci%C3%B3n)
6. [Instalación y Despliegue](https://www.google.com/search?q=%23instalaci%C3%B3n-y-despliegue)
7. [Guía de Pruebas y Validación](https://www.google.com/search?q=%23gu%C3%ADa-de-pruebas-y-validaci%C3%B3n)
8. [Mantenimiento y Limpieza](https://www.google.com/search?q=%23mantenimiento-y-limpieza)

---

## 📝 Descripción del Proyecto

Este proyecto implementa una infraestructura centralizada de **Gestión de Identidad y Acceso (IAM)** utilizando software libre sobre Linux. El sistema provee autenticación unificada (Single Sign-On) y servicios de red esenciales para un entorno académico simulado.

### Características Implementadas

* **Directorio Activo (OpenLDAP):** Base de datos jerárquica con backend MDB, estructurada por niveles académicos (Pregrado/Postgrado).
* **Autenticación Kerberos (MIT KDC):** Protocolo de seguridad para gestión de tickets y autenticación sin transmisión de contraseñas en texto plano.
* **Resolución de Nombres (Bind9):** Servidor DNS maestro con zonas directas e inversas configuradas dinámicamente según la red detectada.
* **Sincronización de Tiempo (Chrony):** Servidor NTP configurado en *Stratum 10* para operar como autoridad de tiempo incluso en redes aisladas (Host-Only).
* **Cliente Unificado:** Script de autoconfiguración que integra PAM, NSS y montaje automático de directorios (`mkhomedir`).

---

## 🏗 Arquitectura del Sistema

El sistema opera bajo un modelo Cliente-Servidor estricto. A continuación se detalla la topología lógica y de red:

```text
+-----------------------------+                             +-------------------------------------+
|    CLIENTE (Workstation)    |                             |      SERVIDOR: fis.epn.edu.ec       |
+-----------------------------+                             +-------------------------------------+
|                             |                             |                                     |
|   [ Módulo PAM  ]           |      Consulta DNS           |           [ DNS - Bind9  ]          |
|   [ NSS Switch  ]           +---- (UDP 53) -------------->+                                     |
|   [ Cliente SSH ]           |                             |                                     |
|                             |                             |                                     |
|                             |      Sincronización Hora    |           [ NTP - Chrony ]          |
|                             +---- (UDP 123) ------------->+                                     |
|                             |                             |                                     |
|                             |                             |                                     |
|                             |      Autenticación          |           [ Kerberos KDC ]          |
|                             +---- (UDP/TCP 88) ---------->+                                     |
|                             |                             |                                     |
|                             |                             |                                     |
|                             |      Info. de Usuario       |           [ OpenLDAP     ]          |
|                             +---- (TCP 389) ------------->+                                     |
|                             |                             |                                     |
+-----------------------------+                             +-------------------------------------+
```

---

## 💻 Entorno de Virtualización

Se han utilizado Máquinas Virtuales (MVs) en **VirtualBox** con las siguientes especificaciones para garantizar rendimiento y estabilidad:

### Especificaciones de Hardware (Por MV)

* **CPU:** 4 vCPUs
* **RAM:** 2048 MB (2 GB)
* **Disco:** 25 GB (Dinámico)
* **OS:** Ubuntu Server 24.04 LTS

### Configuración de Red (Crítico)

Para garantizar la conectividad entre las MVs y la salida a internet, se recomienda uno de los siguientes esquemas:

#### Opción A: Modo Puente (Bridged) - *Preferida*

* **Configuración:** Un solo adaptador en modo "Adaptador Puente".
* **Ventaja:** Las MVs son visibles en la red local física y tienen internet directo.
* **Requisito:** La red física (router/switch) debe permitir múltiples MACs por puerto y asignar IPs por DHCP.

#### Opción B: NAT + Red Solo-Anfitrión (Host-Only) - *Recomendada para Labs*

Ideal para entornos universitarios con restricciones de red (Port Security).

1. **Adaptador 1:** `NAT` (Permite descargar paquetes de internet).
2. **Adaptador 2:** `Red Solo-Anfitrión` (Crea una red privada entre MVs y el Host).
* *Rango Típico:* `192.168.xx.xx` (Ej: 192.168.24.x)
* **IMPORTANTE:** Al ejecutar el script del servidor, cuando solicite la IP, **ingrese manualmente la IP del adaptador Solo-Anfitrión** (ej. `192.168.24.4`), ignorando la IP de NAT.



**Nombres de Host Sugeridos:**

* **Servidor:** `server` (Usuario: `fis`)
* **Cliente:** `client` (Usuario: `user`)

---

## 🌳 Esquema de Directorio (DIT)

El Árbol de Información de Directorio ha sido diseñado para escalabilidad:

```text
dc=fis,dc=epn,dc=edu,dc=ec
├── ou=People
│   ├── ou=Estudiantes
│   │   ├── ou=Pregrado
│   │   │   ├── ou=Computacion  <-- (Usuario: mcumbal)
│   │   │   ├── ou=Software
│   │   │   └── ou=SistemasInfo
│   │   └── ou=Postgrado
│   │       ├── ou=MSc_IA
│   │       └── ou=MSc_Ciberseguridad
│   ├── ou=Docentes             <-- (Usuario: emafla)
│   └── ou=Administrativos
├── ou=Groups
│   ├── cn=All_Estudiantes_Pregrado (GID 5000)
│   ├── cn=All_Docentes (GID 6000)
│   └── cn=Admins_Sistema (GID 7000)
└── ou=Devices (Inventario de equipos)

```

---

## ⚙️ Parámetros de Configuración

| Parámetro | Valor | Descripción |
| --- | --- | --- |
| **Dominio DNS** | `fis.epn.edu.ec` | Zona de autoridad del servidor |
| **Realm Kerberos** | `FIS.EPN.EDU.EC` | Reino de autenticación (Case Sensitive) |
| **Admin DN** | `cn=admin,dc=fis...` | Superusuario LDAP |
| **Password Admin** | `FIS2025B` | Contraseña maestra para root, kadmin y ldap |
| **Usuarios Prueba** | `mcumbal` / `emafla` | Contraseña por defecto: `FIS2025B` |

---

## 🚀 Instalación y Despliegue

### 1. Preparación

Transfiera los scripts a sus respectivas máquinas virtuales (puede usar `scp`, carpetas compartidas o `git clone`).

### 2. Despliegue del Servidor

En la máquina **Server**:

```bash
# 1. Asignar permisos de ejecución
chmod +x CumbalM-Proyecto2-Server.sh

# 2. Ejecutar el script (requiere sudo)
sudo ./CumbalM-Proyecto2-Server.sh

```

*Siga las instrucciones en pantalla. Si usa la configuración de red "Host-Only", asegúrese de escribir la IP de la red privada cuando el script lo pregunte.*

### 3. Vinculación del Cliente

En la máquina **Client**:

```bash
# 1. Asignar permisos
chmod +x CumbalM-Cliente.sh

# 2. Ejecutar
sudo ./CumbalM-Cliente.sh

```

*El script solicitará la IP del Servidor. Ingrese la misma IP configurada en el paso anterior.*

---

## ✅ Guía de Pruebas y Validación

### En el Servidor (Verificación de Infraestructura)

1. **DNS (Bind9):** Verificar que el servidor se resuelva a sí mismo.
```bash
nslookup server.fis.epn.edu.ec

```


2. **NTP (Chrony):** Verificar estado de sincronización (debe marcarse como referencia).
```bash
chronyc tracking

```


3. **LDAP & NSS:** Verificar que el sistema operativo "vea" a los usuarios del directorio.
```bash
getent passwd mcumbal
# Salida esperada: mcumbal:x:5001:5000:Mateo Cumbal:/home/mcumbal:/bin/bash

```


4. **Kerberos:** Verificar emisión de tickets administrativos.
```bash
kadmin.local -q "listprincs"

```



### En el Cliente (Prueba de Integración)

1. **Conectividad:**
```bash
ping -c 2 server.fis.epn.edu.ec

```


2. **Sincronización de Tiempo:** (Indispensable para Kerberos)
```bash
chronyc sources -v
# Debe aparecer un asterisco (*) junto a la IP del servidor.

```


3. **Inicio de Sesión Centralizado (Prueba Final):**
```bash
su - mcumbal

```


* **Contraseña:** `FIS2025B`
* **Resultado:** El prompt debe cambiar a `mcumbal@client:~$` y debe crearse automáticamente el directorio `/home/mcumbal`.



---

## 🧹 Mantenimiento y Limpieza

Si necesita reiniciar el laboratorio desde cero en la misma máquina virtual, utilice el siguiente script de limpieza profunda.
**ADVERTENCIA:** Esto eliminará **toda** configuración de red, usuarios LDAP y bases de datos Kerberos.

Guarde el siguiente código como `reset_lab.sh`:

```bash
#!/bin/bash
# Script de Limpieza Profunda - Proyecto FIS
# Autor: Mateo Cumbal

if [ "$EUID" -ne 0 ]; then
  echo "Ejecutar como root (sudo)."
  exit 1
fi

echo "⚠️  INICIANDO LIMPIEZA TOTAL DEL SISTEMA..."
read -p "Presione ENTER para confirmar el borrado de servicios..."

# 1. Detener servicios
echo "[1/6] Deteniendo servicios..."
systemctl stop bind9 named slapd krb5-kdc krb5-admin-server chrony nscd nslcd 2>/dev/null
# Matar procesos zombies o colgados
killall -9 slapd krb5kdc named 2>/dev/null

# 2. Deshabilitar servicios al inicio
systemctl disable bind9 named slapd krb5-kdc krb5-admin-server chrony nscd nslcd 2>/dev/null

# 3. Purga de Paquetes
echo "[2/6] Desinstalando paquetes..."
apt-get purge -y bind9 bind9utils bind9-doc chrony krb5-kdc krb5-admin-server \
    krb5-user slapd ldap-utils libnss-ldapd libpam-ldapd nscd nslcd dnsutils

# 4. Borrado de Datos y Configuraciones (Deep Clean)
echo "[3/6] Eliminando bases de datos y configuraciones residuales..."
rm -rf /var/lib/ldap /etc/ldap /var/backups/slapd*
rm -rf /var/lib/krb5kdc /etc/krb5kdc /var/log/krb5
rm -rf /etc/bind /var/cache/bind /var/lib/bind
rm -rf /etc/chrony /var/lib/chrony
rm -f /etc/krb5.conf /etc/krb5.keytab /etc/nslcd.conf

# 5. Restaurar archivos del sistema (Opcional - Prevención)
echo "[4/6] Restaurando nsswitch.conf..."
if [ -f /etc/nsswitch.conf ]; then
    sed -i 's/ ldap//g' /etc/nsswitch.conf
fi

# 6. Limpieza final
echo "[5/6] Limpiando dependencias..."
apt-get autoremove -y
apt-get clean

echo "✅ Sistema limpio. Listo para una nueva instalación."

```