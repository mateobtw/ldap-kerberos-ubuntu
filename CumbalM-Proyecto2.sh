#!/bin/bash
# ====================================================================
# PROYECTO 2 - Servicio Integrado de Directorio y Autenticación (FIS)
# Autor: Mateo Cumbal
# ====================================================================

# 1. VERIFICACIÓN DE SUPERUSUARIO
if [ "$EUID" -ne 0 ]; then
  echo " ERROR: Este script debe ejecutarse como root."
  echo "Prueba: sudo $0"
  exit 1
fi

# ====================================================================
# CONFIGURACIÓN Y AUTODETECCIÓN
# ====================================================================
echo "===   CONFIGURACIÓN DEL ENTORNO ==="

# 1. Detectar datos actuales
DETECTED_IP=$(ip -4 addr show | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | grep -v '127.0.0.1' | head -n1)
DETECTED_HOSTNAME=$(hostname)

# 2. Solicitar confirmación o cambio (Variables Principales)
read -p "Hostname del servidor [$DETECTED_HOSTNAME]: " HOSTNAME
HOSTNAME=${HOSTNAME:-$DETECTED_HOSTNAME}

# Colocar una IP visible para el cliente (ambos en la misma red).
read -p "IP del servidor [$DETECTED_IP]: " SERVER_IP
SERVER_IP=${SERVER_IP:-$DETECTED_IP}

read -p "Contraseña de Admin. Por defecto: [FIS2025B]: " PASS
PASS=${PASS:-"FIS2025B"} # Valor por defecto si no detecta o escribe nada

# 3. Variables Fijas (Según tu requerimiento)
DOMAIN="fis.epn.edu.ec"
REALM="FIS.EPN.EDU.EC"
FQDN="${HOSTNAME}.${DOMAIN}"

# 4. CALCULO AUTOMÁTICO DE RED (Magia de Bash)
# Separar la IP en octetos (Ej: 192.168.101.60)
IFS='.' read -r O1 O2 O3 O4 <<< "$SERVER_IP"

# Calcular Subred (Para Chrony) -> 192.168.101.0/24
SUBNET="$O1.$O2.$O3.0/24"

# Calcular Zona Inversa (Para Bind9) -> 101.168.192.in-addr.arpa
REVERSE_ZONE_NAME="$O3.$O2.$O1.in-addr.arpa"
REVERSE_ZONE_FILE="db.$O1.$O2.$O3"

echo ""
echo "CONFIGURACIÓN APLICADA:"
echo "   - FQDN:        $FQDN"
echo "   - IP:          $SERVER_IP"
echo "   - Subred:      $SUBNET"
echo "   - Zona Inv:    $REVERSE_ZONE_NAME"
echo "   - Password:    $PASS"
echo ""
read -p "Presiona ENTER para continuar con la instalación..."

# ====================================================================
# INICIO DE INSTALACIÓN
# ====================================================================

echo "=== INICIANDO INSTALACIÓN AUTOMATIZADA ==="

# 2. VERIFICAR CONEXIÓN A INTERNET
echo "[1/10] Verificando conexión a internet..."
if ! ping -c 1 8.8.8.8 &> /dev/null; then
    echo "ADVERTENCIA: No se detecta salida a internet."
    read -p "¿Continuar de todos modos? (s/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Ss]$ ]]; then exit 1; fi
else
    echo "Internet detectado."
fi

# 3. PREPARAR ENTORNO
echo "[2/10] Configurando sistema base..."
hostnamectl set-hostname $HOSTNAME
# Limpiar hosts previos y añadir el nuevo
sed -i "/$FQDN/d" /etc/hosts
sed -i "/$HOSTNAME/d" /etc/hosts
echo "$SERVER_IP $FQDN $HOSTNAME" >> /etc/hosts
timedatectl set-timezone America/Guayaquil

# 4. CONFIGURACIÓN PREVIA DE DEBCONF
echo "[3/10] Configurando respuestas automáticas..."
export DEBIAN_FRONTEND=noninteractive

# Kerberos
echo "krb5-config krb5-config/default_realm string $REALM" | debconf-set-selections
echo "krb5-config krb5-config/kerberos_servers string $FQDN" | debconf-set-selections
echo "krb5-config krb5-config/admin_server string $FQDN" | debconf-set-selections
echo "krb5-config krb5-config/add_servers_realm string $REALM" | debconf-set-selections
echo "krb5-config krb5-config/add_servers boolean true" | debconf-set-selections
echo "krb5-config krb5-config/read_config boolean true" | debconf-set-selections

# LDAP
echo "slapd slapd/internal/generated_adminpw password $PASS" | debconf-set-selections
echo "slapd slapd/internal/adminpw password $PASS" | debconf-set-selections
echo "slapd slapd/password2 password $PASS" | debconf-set-selections
echo "slapd slapd/password1 password $PASS" | debconf-set-selections
echo "slapd slapd/domain string $DOMAIN" | debconf-set-selections
echo "slapd shared/organization string FIS" | debconf-set-selections
echo "slapd slapd/backend select MDB" | debconf-set-selections
echo "slapd slapd/no_configuration boolean false" | debconf-set-selections
echo "slapd slapd/purge_database boolean false" | debconf-set-selections
echo "slapd slapd/move_old_database boolean true" | debconf-set-selections

# 5. INSTALACIÓN DE PAQUETES
echo "[4/10] Actualizando sistema e instalando paquetes..."
apt-get update -qq
apt-get install -y bind9 bind9utils bind9-doc chrony krb5-kdc krb5-admin-server krb5-user slapd ldap-utils libnss-ldapd libpam-ldapd nscd dnsutils net-tools whois

# --- CONFIGURACIÓN DINÁMICA DE CHRONY ---
echo "Configurando servidor NTP (Chrony)..."
echo "allow $SUBNET" >> /etc/chrony/chrony.conf
echo "local stratum 10" >> /etc/chrony/chrony.conf
systemctl restart chrony

# 6. CONFIGURACIÓN DE DNS (BIND9)
echo "[5/10] Configurando DNS..."

systemctl stop systemd-resolved 2>/dev/null
systemctl disable systemd-resolved 2>/dev/null

cat > /etc/bind/named.conf.options <<EOF
options {
    directory "/var/cache/bind";
    recursion yes;
    allow-query { any; };
    dnssec-validation no;
    listen-on-v6 { any; };
    forwarders { 8.8.8.8; 1.1.1.1; };
    forward only;
};
EOF

# Zonas dinámicas
cat > /etc/bind/named.conf.local <<EOF
zone "$DOMAIN" {
    type master;
    file "/etc/bind/db.$DOMAIN";
    allow-transfer { none; };
};

zone "$REVERSE_ZONE_NAME" {
    type master;
    file "/etc/bind/$REVERSE_ZONE_FILE";
    allow-transfer { none; };
};
EOF

# Zona directa
cat > /etc/bind/db.$DOMAIN <<EOF
\$ORIGIN $DOMAIN.
\$TTL 86400
@       IN      SOA     $FQDN. admin.$DOMAIN. (
                        2025012601 ; Serial
                        3600       ; Refresh
                        1800       ; Retry
                        604800     ; Expire
                        86400 )    ; Minimum TTL

@       IN      NS      $FQDN.
@       IN      A       $SERVER_IP
$HOSTNAME IN    A       $SERVER_IP
ldap      IN    CNAME   $FQDN.
kerberos  IN    CNAME   $FQDN.
ns1       IN    A       $SERVER_IP
EOF

# Zona inversa dinámica
cat > /etc/bind/$REVERSE_ZONE_FILE <<EOF
\$ORIGIN $REVERSE_ZONE_NAME.
\$TTL 86400
@       IN      SOA     $FQDN. admin.$DOMAIN. (
                        2025012601 ; Serial
                        3600       ; Refresh
                        1800       ; Retry
                        604800     ; Expire
                        86400 )    ; Minimum TTL

@       IN      NS      $FQDN.
$O4      IN      PTR     $FQDN.
EOF

# Configurar DNS local
cat > /etc/resolv.conf <<EOF
nameserver $SERVER_IP
nameserver 8.8.8.8
search $DOMAIN
EOF
chattr +i /etc/resolv.conf 2>/dev/null

# 7. CONFIGURACIÓN DE KERBEROS
echo "[6/10] Configurando Kerberos..."

cat > /etc/krb5.conf <<EOF
[libdefaults]
    default_realm = $REALM
    dns_lookup_realm = false
    dns_lookup_kdc = true
    ticket_lifetime = 24h
    renew_lifetime = 7d
    forwardable = true
    default_tgs_enctypes = aes256-cts-hmac-sha1-96 aes128-cts-hmac-sha1-96
    default_tkt_enctypes = aes256-cts-hmac-sha1-96 aes128-cts-hmac-sha1-96
    permitted_enctypes = aes256-cts-hmac-sha1-96 aes128-cts-hmac-sha1-96

[realms]
    $REALM = {
        kdc = $FQDN:88
        admin_server = $FQDN:749
        default_domain = $DOMAIN
    }

[domain_realm]
    .$DOMAIN = $REALM
    $DOMAIN = $REALM

[logging]
    kdc = FILE:/var/log/krb5/kdc.log
    admin_server = FILE:/var/log/krb5/kadmin.log
    default = FILE:/var/log/krb5/krb5lib.log
EOF

mkdir -p /var/log/krb5
cat > /etc/krb5kdc/kdc.conf <<EOF
[kdcdefaults]
    kdc_ports = 750,88

[realms]
    $REALM = {
        database_name = /var/lib/krb5kdc/principal
        admin_keytab = FILE:/etc/krb5kdc/kadm5.keytab
        acl_file = /etc/krb5kdc/kadm5.acl
        key_stash_file = /etc/krb5kdc/stash
        max_life = 10h 0m 0s
        max_renewable_life = 7d 0h 0m 0s
        master_key_type = aes256-cts
        supported_enctypes = aes256-cts:normal aes128-cts:normal
        default_principal_flags = +preauth
    }
EOF

echo "*/admin@$REALM *" > /etc/krb5kdc/kadm5.acl

# 8. INICIALIZAR BASES DE DATOS
echo "[7/10] Inicializando bases de datos..."
systemctl restart named
systemctl enable named

echo "Creando base de datos Kerberos..."
# Intentar destruir previa si existe para evitar errores en re-instalación
kdb5_util destroy -f 2>/dev/null
kdb5_util create -s -r $REALM -P "$PASS" <<EOF
yes
EOF

systemctl start krb5-kdc krb5-admin-server
systemctl enable krb5-kdc krb5-admin-server

kadmin.local -q "addprinc -pw $PASS root/admin@$REALM" <<EOF
yes
EOF

# 9. CONFIGURACIÓN DE LDAP
echo "[8/10] Configurando LDAP..."
systemctl restart slapd
sleep 3

HASH=$(slappasswd -s "$PASS")
cat > /tmp/rootpw.ldif <<EOF
dn: olcDatabase={0}config,cn=config
changetype: modify
replace: olcRootPW
olcRootPW: $HASH
EOF
ldapmodify -Y EXTERNAL -H ldapi:/// -f /tmp/rootpw.ldif

cat > /tmp/modules.ldif <<EOF
dn: cn=module,cn=config
objectClass: olcModuleList
cn: module
olcModulePath: /usr/lib/ldap
olcModuleLoad: back_mdb.la
olcModuleLoad: memberof.la
olcModuleLoad: refint.la
olcModuleLoad: ppolicy.la
EOF
ldapadd -Y EXTERNAL -H ldapi:/// -f /tmp/modules.ldif 2>/dev/null

cat > /tmp/database.ldif <<EOF
dn: olcDatabase={1}mdb,cn=config
objectClass: olcDatabaseConfig
objectClass: olcMdbConfig
olcDatabase: {1}mdb
olcSuffix: dc=fis,dc=epn,dc=edu,dc=ec
olcRootDN: cn=admin,dc=fis,dc=epn,dc=edu,dc=ec
olcRootPW: $HASH
olcDbDirectory: /var/lib/ldap
olcDbIndex: objectClass eq
olcDbIndex: uid eq,pres,sub
olcDbIndex: cn eq,pres,sub
olcDbIndex: sn eq,pres,sub
olcDbIndex: mail eq
olcAccess: to attrs=userPassword
  by self write
  by anonymous auth
  by dn="cn=admin,dc=fis,dc=epn,dc=edu,dc=ec" write
  by * none
olcAccess: to *
  by self write
  by dn="cn=admin,dc=fis,dc=epn,dc=edu,dc=ec" write
  by * read
EOF
# Nota: La base suele crearse sola, pero dejamos el LDIF por si acaso se requiera tuning
# ldapadd -Y EXTERNAL -H ldapi:/// -f /tmp/database.ldif

systemctl start slapd
systemctl enable slapd

# 10. CREAR ESTRUCTURA Y USUARIOS
echo "[9/10] Creando estructura LDAP y usuarios..."
USER_HASH=$(slappasswd -s "$PASS")

# (Aquí va tu LDIF gigante original, no ha cambiado, usa las variables $PASS y $DOMAIN)
cat > /tmp/estructura-completa.ldif <<EOF
# ... (Estructura base, igual que tu script original) ...
dn: ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: People

dn: ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Devices

dn: ou=Groups,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Groups

dn: ou=Services,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Services

dn: ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Estudiantes

dn: ou=Docentes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Docentes

dn: ou=Administrativos,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Administrativos

dn: ou=Tecnicos,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Tecnicos

dn: ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Pregrado

dn: ou=Postgrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Postgrado

dn: ou=Computacion,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Computacion

dn: ou=Software,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Software

dn: ou=SistemasInfo,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: SistemasInfo

dn: ou=CienciaDatosIA,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: CienciaDatosIA

dn: ou=MSc_IA,ou=Postgrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: MSc_IA

dn: ou=MSc_Ciberseguridad,ou=Postgrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: MSc_Ciberseguridad

dn: ou=Servidores,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Servidores

dn: ou=Labs_Investigacion,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Labs_Investigacion

dn: ou=Labs_Docencia,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Labs_Docencia

dn: ou=Staff_PCs,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Staff_PCs

dn: ou=ADA,ou=Labs_Investigacion,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: ADA

dn: ou=SmartLab,ou=Labs_Investigacion,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: SmartLab

dn: ou=Lab_305,ou=Labs_Docencia,ou=Devices,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: organizationalUnit
ou: Lab_305

dn: cn=All_Estudiantes_Pregrado,ou=Groups,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: posixGroup
cn: All_Estudiantes_Pregrado
gidNumber: 5000
memberUid: mcumbal

dn: cn=All_Docentes,ou=Groups,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: posixGroup
cn: All_Docentes
gidNumber: 6000
memberUid: emafla

dn: cn=Admins_Sistema,ou=Groups,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: posixGroup
cn: Admins_Sistema
gidNumber: 7000

dn: cn=Acceso_ADA,ou=Groups,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: posixGroup
cn: Acceso_ADA
gidNumber: 8001

dn: uid=mcumbal,ou=Computacion,ou=Pregrado,ou=Estudiantes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
uid: mcumbal
cn: Mateo Cumbal
sn: Cumbal
givenName: Mateo
mail: mcumbal@$DOMAIN
userPassword: $USER_HASH
uidNumber: 5001
gidNumber: 5000
homeDirectory: /home/mcumbal
loginShell: /bin/bash

dn: uid=emafla,ou=Docentes,ou=People,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
uid: emafla
cn: Enrique Mafla
sn: Mafla
givenName: Enrique
mail: emafla@$DOMAIN
userPassword: $USER_HASH
uidNumber: 6001
gidNumber: 6000
homeDirectory: /home/emafla
loginShell: /bin/bash

dn: uid=bind_moodle,ou=Services,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: account
objectClass: simpleSecurityObject
uid: bind_moodle
userPassword: $USER_HASH
description: Cuenta de servicio para Moodle

dn: uid=bind_auth_wifi,ou=Services,dc=fis,dc=epn,dc=edu,dc=ec
objectClass: account
objectClass: simpleSecurityObject
uid: bind_auth_wifi
userPassword: $USER_HASH
description: Cuenta de servicio para Radius/WiFi
EOF

ldapadd -x -D "cn=admin,dc=fis,dc=epn,dc=edu,dc=ec" -w "$PASS" -f /tmp/estructura-completa.ldif

echo "Creando usuarios en Kerberos..."
kadmin.local -q "addprinc -pw $PASS mcumbal@$REALM"
kadmin.local -q "addprinc -pw $PASS emafla@$REALM"

# 11. FINALIZACIÓN Y VERIFICACIÓN
echo "[10/10] Finalizando instalación..."

systemctl restart chrony named krb5-kdc krb5-admin-server slapd nscd
CURRENT_IP=$(ip -4 addr show | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | grep -v '127.0.0.1' | head -n1)

echo ""
echo "=== VERIFICACIÓN ==="
if [ "$CURRENT_IP" != "$SERVER_IP" ]; then
    echo "LA IP HA CAMBIADO O NO COINCIDE"
    echo "   Configuraste: $SERVER_IP"
    echo "   Detectada:    $CURRENT_IP"
    echo "   Por favor, ajusta tu Netplan para usar $SERVER_IP y reinicia (De todas formas, puede iniciar)."
else
    echo "IP Correcta ($SERVER_IP)"
fi
echo "   DNS:   nslookup $FQDN"
echo "   KRB5:  kinit mcumbal"
echo "   LDAP:  ldapsearch -x -b 'dc=fis,dc=epn,dc=edu,dc=ec' uid=mcumbal"

echo ""
echo "Script finalizado. By: CumbalM"
rm -f /tmp/*.ldif /tmp/*.conf 2>/dev/null