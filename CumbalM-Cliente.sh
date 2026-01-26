#!/bin/bash
# ====================================================================
# PROYECTO 2 - Configuración de Cliente Unificado (FIS)
# Autor: Mateo Cumbal
# Descripción: Une este equipo al dominio LDAP/Kerberos/DNS
# ====================================================================

# 1. VERIFICACIÓN DE SUPERUSUARIO
if [ "$EUID" -ne 0 ]; then
  echo "ERROR: Este script debe ejecutarse como root."
  echo "Prueba: sudo $0"
  exit 1
fi

# ====================================================================
# CONFIGURACIÓN Y VARIABLES
# ====================================================================
echo "=== ⚙️  CONFIGURACIÓN DEL CLIENTE ==="

# 1. Solicitar la IP del Servidor (CRÍTICO)
read -p "Ingresa la IP del SERVIDOR (Ej: 192.168.101.50): " SERVER_IP

if [[ -z "$SERVER_IP" ]]; then
    echo "Error: Necesito la IP del servidor para continuar."
    exit 1
fi

# 2. Variables del Proyecto (Deben coincidir con el servidor)
DOMAIN="fis.epn.edu.ec"
REALM="FIS.EPN.EDU.EC"
SERVER_FQDN="server.${DOMAIN}"

echo ""
echo "DATOS A CONFIGURAR:"
echo "   - Servidor IP:   $SERVER_IP"
echo "   - Servidor FQDN: $SERVER_FQDN"
echo "   - Dominio:       $DOMAIN"
echo "   - Realm:         $REALM"
echo ""
read -p "Presiona ENTER para conectar este cliente..."

# ====================================================================
# INICIO DE CONFIGURACIÓN
# ====================================================================

echo "=== INICIANDO VINCULACIÓN AL DOMINIO ==="

# 1. CONFIGURAR DNS (PRIORIDAD MÁXIMA)
echo "[1/6] Configurando resolución DNS..."
# Forzamos el DNS para que apunte al servidor inmediatamente
systemctl stop systemd-resolved 2>/dev/null
rm -f /etc/resolv.conf
cat > /etc/resolv.conf <<EOF
nameserver $SERVER_IP
nameserver 8.8.8.8
search $DOMAIN
EOF
# Bloqueamos el archivo para que DHCP no lo rompa durante la prueba
chattr +i /etc/resolv.conf 2>/dev/null

# Prueba rápida de resolución
if ping -c 1 $SERVER_FQDN &> /dev/null; then
    echo "   DNS configurado correctamente. Veo al servidor."
else
    echo "    ADVERTENCIA: No logro hacer ping a $SERVER_FQDN."
    echo "       Verifica que la IP sea correcta y el firewall del servidor permita Ping."
fi

# 2. PRE-CONFIGURAR DEBCONF (Evitar preguntas interactivas)
echo "[2/6] Configurando respuestas automáticas..."
export DEBIAN_FRONTEND=noninteractive

# LDAP (nslcd)
echo "nslcd nslcd/ldap-uris string ldap://$SERVER_IP/" | debconf-set-selections
echo "nslcd nslcd/ldap-base string dc=fis,dc=epn,dc=edu,dc=ec" | debconf-set-selections
echo "nslcd nslcd/ldap-reqcert select never" | debconf-set-selections
echo "libnss-ldapd libnss-ldapd/nsswitch multiselect group, passwd, shadow" | debconf-set-selections
echo "libnss-ldapd libnss-ldapd/clean_nsswitch boolean false" | debconf-set-selections

# Kerberos
echo "krb5-config krb5-config/default_realm string $REALM" | debconf-set-selections
echo "krb5-config krb5-config/kerberos_servers string $SERVER_FQDN" | debconf-set-selections
echo "krb5-config krb5-config/admin_server string $SERVER_FQDN" | debconf-set-selections

# 3. INSTALAR PAQUETES
echo "[3/6] Instalando paquetes de cliente..."
apt-get update -qq
apt-get install -y \
    libnss-ldapd libpam-ldapd nslcd \
    krb5-user \
    chrony \
    dnsutils net-tools \
    auth-client-config

# 4. CONFIGURAR SINCRONIZACIÓN DE HORA (CHRONY)
echo "[4/6] Sincronizando relojes..."
# Borrar pool por defecto y apuntar al servidor
sed -i '/pool/d' /etc/chrony/chrony.conf
sed -i '/server/d' /etc/chrony/chrony.conf
echo "server $SERVER_IP iburst" >> /etc/chrony/chrony.conf
systemctl restart chrony
sleep 3 # Dar tiempo para sincronizar

# 5. CONFIGURAR AUTENTICACIÓN Y NSS
echo "[5/6] Finalizando configuración de identidad..."

# Configurar Kerberos explícitamente (asegurar archivo)
cat > /etc/krb5.conf <<EOF
[libdefaults]
    default_realm = $REALM
    dns_lookup_realm = false
    dns_lookup_kdc = true
    ticket_lifetime = 24h
    renew_lifetime = 7d
    forwardable = true

[realms]
    $REALM = {
        kdc = $SERVER_FQDN
        admin_server = $SERVER_FQDN
    }

[domain_realm]
    .$DOMAIN = $REALM
    $DOMAIN = $REALM
EOF

# Configurar nslcd.conf (asegurar archivo)
cat > /etc/nslcd.conf <<EOF
uid nslcd
gid nslcd
uri ldap://$SERVER_IP/
base dc=fis,dc=epn,dc=edu,dc=ec
EOF
chmod 600 /etc/nslcd.conf
systemctl restart nslcd

# Habilitar creación automática de Home Directory (mkhomedir)
echo "session required pam_mkhomedir.so skel=/etc/skel umask=0077" >> /etc/pam.d/common-session
# Forzar actualización de PAM
pam-auth-update --enable mkhomedir --package

# 6. VERIFICACIÓN AUTOMÁTICA
echo "[6/6] Ejecutando pruebas de validación..."
echo ""
echo "=== REPORTE DE ESTADO DEL CLIENTE ==="

# PRUEBA 1: DNS
echo -n "1. DNS ($SERVER_FQDN): "
IP_RES=$(dig +short $SERVER_FQDN)
if [ "$IP_RES" == "$SERVER_IP" ]; then
    echo " OK ($IP_RES)"
else
    echo " FALLÓ (Resolvió: $IP_RES)"
fi

# PRUEBA 2: NTP
echo -n "2. Tiempo (NTP): "
if chronyc sources | grep -q "$SERVER_IP"; then
    echo " Sincronizado"
else
    echo " No sincronizado"
fi

# PRUEBA 3: LDAP (Visibilidad)
echo -n "3. LDAP (Usuario mcumbal): "
if getent passwd mcumbal > /dev/null; then
    echo " Visible"
    getent passwd mcumbal
else
    echo " No encontrado (Revisa nslcd)"
fi

# PRUEBA 4: KERBEROS (Login simulado)
echo ""
echo "4. Kerberos (Prueba Manual Requerida):"
echo "   Intenta obtener un ticket ejecutando:"
echo "    kinit mcumbal"
echo ""

echo "===  CLIENTE CONFIGURADO ==="
echo "Para probar el acceso completo, intenta:"
echo "su - mcumbal"
echo "(Usa la contraseña: FIS2025B)"
echo ""
echo "Script finalizado. By: CumbalM"