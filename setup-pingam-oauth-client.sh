#!/bin/bash

################################################################################
# PingAM OAuth Client Setup Script
# 
# Description: This script creates and configures OAuth clients in PingAM using
#              both standard client_secret_basic and mTLS authentication methods.
#              It generates certificates, creates truststores, and provides
#              Tomcat configuration instructions for mTLS support.
#
# Author: Mark Nienaber
# Date: 2025-08-20
# Version: 1.0
#
# Prerequisites:
#   - openssl command available
#   - keytool command available (Java JDK)
#   - curl command available
#   - PingAM admin credentials
#
# Usage: ./setup-pingam-oauth-client.sh
#   Interactive menu will be displayed on startup
#
################################################################################

set -e

# Configuration
PINGAM_BASE_URL="http://am.example.com:8081/am"
PINGAM_HTTPS_URL="https://am.example.com:8443/am"
REALM="alpha"
CLIENT_ID="clientcredsapp"
CLIENT_NAME="clientcredsapp"
CLIENT_PASSWORD="password"
MTLS_CLIENT_ID="mtlsclient"
MTLS_CLIENT_NAME="mtlsclient"
MTLS_CLIENT_PASSWORD="password"
CLIENT_CERT_P12="./key/new-client-cert.p12"
CLIENT_CERT_PEM="./key/new-client-cert.pem"
CLIENT_KEY_PEM="./key/new-client-key.pem"
P12_PASSWORD="password"
ADMIN_USERNAME="${PINGAM_ADMIN_USER:-amadmin}"
ADMIN_PASSWORD="${PINGAM_ADMIN_PASSWORD:-password}"
SCOPES="openid profile"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

################################################################################
# Logging Functions
################################################################################

# Function: log_info
# Description: Outputs an informational message in green color
# Parameters: $1 - Message to display
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1" >&2
}

# Function: log_warn
# Description: Outputs a warning message in yellow color
# Parameters: $1 - Message to display
log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1" >&2
}

# Function: log_error
# Description: Outputs an error message in red color
# Parameters: $1 - Message to display
log_error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

################################################################################
# Prerequisite and Setup Functions
################################################################################

# Function: check_prerequisites
# Description: Verifies that all required tools are available and creates
#              necessary directories
# Parameters: None
# Returns: Exits with error code 1 if prerequisites are not met
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check if required tools are available
    if ! command -v curl &> /dev/null; then
        log_error "curl is required but not installed"
        exit 1
    fi
    
    if ! command -v openssl &> /dev/null; then
        log_error "openssl is required but not installed"
        exit 1
    fi
    
    if ! command -v keytool &> /dev/null; then
        log_error "keytool is required but not installed (part of Java JDK)"
        exit 1
    fi
    
    if ! command -v jq &> /dev/null; then
        log_warn "jq not found - JSON responses will not be formatted"
    fi
    
    # Create key directory if it doesn't exist
    if [[ ! -d "./key" ]]; then
        log_info "Creating key directory..."
        mkdir -p ./key
    fi
    
    log_info "Prerequisites check passed"
}

# Function: generate_client_certificates
# Description: Generates private key, self-signed certificate, and PKCS#12 bundle
#              for mTLS client authentication
# Parameters: None
# Creates: CLIENT_KEY_PEM, CLIENT_CERT_PEM, CLIENT_CERT_P12 files
generate_client_certificates() {
    log_info "Generating new client certificates..."
    
    # Certificate details
    local subject="/C=US/ST=California/L=San Francisco/O=Test Org/OU=IT/CN=mtlsclient"
    local validity_days=365
    
    log_info "→ Generating private key..."
    openssl genrsa -out "${CLIENT_KEY_PEM}" 2048
    
    log_info "→ Generating self-signed certificate..."
    openssl req -new -x509 -key "${CLIENT_KEY_PEM}" -out "${CLIENT_CERT_PEM}" \
        -days ${validity_days} -subj "${subject}"
    
    log_info "→ Creating PKCS#12 certificate bundle..."
    openssl pkcs12 -export -out "${CLIENT_CERT_P12}" \
        -inkey "${CLIENT_KEY_PEM}" -in "${CLIENT_CERT_PEM}" \
        -passout pass:${P12_PASSWORD}
    
    log_info "✓ Client certificates generated successfully"
    log_info "  - Private key: ${CLIENT_KEY_PEM}"
    log_info "  - Certificate: ${CLIENT_CERT_PEM}"
    log_info "  - PKCS#12 bundle: ${CLIENT_CERT_P12}"
}

# Function: create_truststore
# Description: Creates a PKCS#12 truststore and imports the client certificate
#              for Tomcat mTLS configuration
# Parameters: None
# Creates: trustedclients.p12 truststore file
# Returns: 0 on success
create_truststore() {
    log_info "Creating truststore and importing client certificate..."
    
    local truststore_file="./key/trustedclients.p12"
    local truststore_password="changeit"
    
    # Remove existing truststore if it exists
    if [[ -f "$truststore_file" ]]; then
        log_info "→ Removing existing truststore..."
        rm "$truststore_file"
    fi
    
    log_info "→ Creating new truststore and importing client certificate..."
    keytool -import -noprompt -trustcacerts \
        -alias mtlsclient \
        -file "${CLIENT_CERT_PEM}" \
        -keystore "$truststore_file" \
        -storetype PKCS12 \
        -storepass "$truststore_password"
    
    log_info "✓ Truststore created successfully: $truststore_file"
    log_info "→ Select option 4 to view Tomcat configuration details"
    
    return 0
}

################################################################################
# Documentation and Instructions Functions
################################################################################

# Function: show_tomcat_instructions
# Description: Displays detailed Tomcat SSL connector configuration instructions
#              for mTLS support including truststore setup
# Parameters: None
show_tomcat_instructions() {
    log_info "Tomcat Configuration Instructions"
    echo >&2
    log_info "1. Copy the truststore to your Tomcat conf directory:"
    echo "   cp ./key/trustedclients.p12 \$TOMCAT_HOME/conf/" >&2
    echo >&2
    log_info "2. Update your Tomcat server.xml SSL connector configuration:"
    echo >&2
    cat >&2 << 'EOF'
<Connector port="8443"
           protocol="org.apache.coyote.http11.Http11NioProtocol"
           maxThreads="150"
           SSLEnabled="true"
           maxParameterCount="1000">
    <UpgradeProtocol className="org.apache.coyote.http2.Http2Protocol" />
    <SSLHostConfig protocols="+TLSv1.3,+TLSv1.2"
                   certificateVerification="optional"
                   truststoreFile="conf/trustedclients.p12"
                   truststorePassword="changeit"
                   truststoreType="PKCS12">
        <Certificate certificateKeystoreFile="conf/am-server.jks"
                     certificateKeystorePassword="changeit"
                     certificateKeyAlias="am-server"
                     certificateKeystoreType="JKS"
                     type="RSA" />
    </SSLHostConfig>
</Connector>
EOF
    echo >&2
    log_info "3. Restart Tomcat to apply the changes"
    echo >&2
    log_info "4. The client certificate details:"
    echo "   - Subject DN: $(openssl x509 -in "$CLIENT_CERT_PEM" -noout -subject | sed 's/subject=//')" >&2
    echo "   - Certificate file: $CLIENT_CERT_PEM" >&2
    echo "   - PKCS#12 bundle: $CLIENT_CERT_P12" >&2
    echo "   - Bundle password: $P12_PASSWORD" >&2
}

################################################################################
# PingAM Authentication Functions
################################################################################

# Function: get_admin_token
# Description: Authenticates with PingAM and retrieves an admin session token
# Parameters: None
# Returns: Outputs the session token on success, exits with error code 1 on failure
# Uses: ADMIN_USERNAME, ADMIN_PASSWORD, PINGAM_BASE_URL environment variables
get_admin_token() {
    log_info "Obtaining admin session token..."
    
    local response_file
    response_file=$(mktemp)
    local status
    status=$(curl -s -X POST \
        -o "$response_file" \
        -w "%{http_code}" \
        "${PINGAM_BASE_URL}/json/realms/root/authenticate" \
        -H "Content-Type: application/json" \
        -H "Accept-API-Version: resource=2.0, protocol=1.0" \
        -H "X-OpenAM-Username: ${ADMIN_USERNAME}" \
        -H "X-OpenAM-Password: ${ADMIN_PASSWORD}" \
        -d "{}")
    
    if [[ "$status" == "200" || "$status" == "201" ]]; then
        log_info "Authentication successful (HTTP $status)"
        
        local admin_token
        if command -v jq &> /dev/null; then
            admin_token=$(jq -r '.tokenId' "$response_file")
        else
            admin_token=$(grep -o '"tokenId":"[^"]*"' "$response_file" | cut -d'"' -f4)
        fi
        
        if [[ -z "$admin_token" || "$admin_token" == "null" ]]; then
            log_error "Failed to extract token from login response"
            cat "$response_file"
            rm "$response_file"
            return 1
        fi
        
        rm "$response_file"
        echo "$admin_token"
    else
        log_error "Authentication failed (HTTP $status)"
        cat "$response_file"
        rm "$response_file"
        return 1
    fi
}





################################################################################
# Menu and User Interface Functions
################################################################################

# Function: show_menu
# Description: Displays the interactive menu options for the script
# Parameters: None
show_menu() {
    echo
    echo "PingAM OAuth Client Management"
    echo "=============================="
    echo "1. Delete existing clients (clientcredsapp, mtlsclient)"
    echo "2. Generate certificates and create OAuth clients"
    echo "3. Test OAuth clients authentication"
    echo "4. Show Tomcat configuration instructions"
    echo "5. Exit"
    echo
}

################################################################################
# OAuth Client Management Functions
################################################################################

# Function: delete_existing_clients
# Description: Deletes existing OAuth clients from PingAM (both standard and mTLS)
# Parameters: None
# Uses: CLIENT_ID, MTLS_CLIENT_ID, REALM, PINGAM_BASE_URL
delete_existing_clients() {
    log_info "Deleting existing OAuth clients..."
    
    local admin_token
    admin_token=$(get_admin_token)
    
    # Delete standard client
    log_info "Deleting standard OAuth client: $CLIENT_ID"
    local response_file
    response_file=$(mktemp)
    local status
    status=$(curl -s -X DELETE \
        -o "$response_file" \
        -w "%{http_code}" \
        -H "iPlanetDirectoryPro: $admin_token" \
        -H "Accept-API-Version: protocol=2.0,resource=1.0" \
        "${PINGAM_BASE_URL}/json/realms/root/realms/${REALM}/realm-config/agents/OAuth2Client/${CLIENT_ID}")
    
    if [[ "$status" == "200" ]]; then
        log_info "✓ Standard OAuth client deleted successfully"
    elif [[ "$status" == "404" ]]; then
        log_warn "Standard OAuth client not found - may already be deleted"
    else
        log_error "✗ Failed to delete standard OAuth client (HTTP $status)"
    fi
    rm "$response_file"
    
    # Delete mTLS client
    log_info "Deleting mTLS OAuth client: $MTLS_CLIENT_ID"
    response_file=$(mktemp)
    status=$(curl -s -X DELETE \
        -o "$response_file" \
        -w "%{http_code}" \
        -H "iPlanetDirectoryPro: $admin_token" \
        -H "Accept-API-Version: protocol=2.0,resource=1.0" \
        "${PINGAM_BASE_URL}/json/realms/root/realms/${REALM}/realm-config/agents/OAuth2Client/${MTLS_CLIENT_ID}")
    
    if [[ "$status" == "200" ]]; then
        log_info "✓ mTLS OAuth client deleted successfully"
    elif [[ "$status" == "404" ]]; then
        log_warn "mTLS OAuth client not found - may already be deleted"
    else
        log_error "✗ Failed to delete mTLS OAuth client (HTTP $status)"
    fi
    rm "$response_file"
    
    log_info "Client deletion completed!"
}

# Function: create_oauth_clients
# Description: Creates both standard and mTLS OAuth clients in PingAM after
#              generating certificates and truststore
# Parameters: None
# Uses: CLIENT_ID, MTLS_CLIENT_ID, CLIENT_PASSWORD, REALM, PINGAM_BASE_URL
create_oauth_clients() {
    log_info "Generating certificates and creating OAuth clients..."
    
    check_prerequisites
    
    # Generate new certificates
    generate_client_certificates
    
    # Create truststore
    create_truststore
    
    # Show Tomcat instructions
    show_tomcat_instructions
    
    echo >&2
    log_info "Proceeding with OAuth client creation..."
    
    local admin_token
    admin_token=$(get_admin_token)
    
    # Create standard OAuth client
    log_info "Creating standard OAuth client: $CLIENT_ID"
    local client_config
    client_config=$(cat <<EOF
{
  "coreOAuth2ClientConfig": {
    "agentgroup": "",
    "status": {"inherited": false, "value": "Active"},
    "userpassword": "$CLIENT_PASSWORD",
    "clientType": {"inherited": false, "value": "Confidential"},
    "loopbackInterfaceRedirection": {"inherited": true, "value": true},
    "redirectionUris": {"inherited": false, "value": []},
    "scopes": {"inherited": false, "value": ["openid"]},
    "defaultScopes": {"inherited": false, "value": []},
    "clientName": {"inherited": false, "value": ["$CLIENT_NAME"]},
    "authorizationCodeLifetime": {"inherited": true, "value": 0},
    "refreshTokenLifetime": {"inherited": true, "value": 0},
    "accessTokenLifetime": {"inherited": true, "value": 0}
  },
  "advancedOAuth2ClientConfig": {
    "grantTypes": {"inherited": false, "value": ["client_credentials"]},
    "tokenEndpointAuthMethod": {"inherited": false, "value": "client_secret_basic"},
    "isConsentImplied": {"inherited": false, "value": false}
  }
}
EOF
)
    
    local response_file
    response_file=$(mktemp)
    local status
    status=$(curl -s -X PUT \
        -o "$response_file" \
        -w "%{http_code}" \
        -H "accept: application/json" \
        -H "Content-Type: application/json" \
        -H "X-Requested-With: ForgeRock Identity Cloud Postman Collection" \
        -H "Cookie: iPlanetDirectoryPro=$admin_token" \
        -d "$client_config" \
        "${PINGAM_BASE_URL}/json/realms/root/realms/${REALM}/realm-config/agents/OAuth2Client/${CLIENT_ID}")
    
    if [[ "$status" == "200" || "$status" == "201" ]]; then
        log_info "✓ Standard OAuth client created successfully (HTTP $status)"
    else
        log_error "✗ Failed to create standard OAuth client (HTTP $status)"
    fi
    rm "$response_file"
    
    # Create mTLS OAuth client
    log_info "Creating mTLS OAuth client: $MTLS_CLIENT_ID"
    
    # Extract subject DN from certificate
    local subject_dn
    subject_dn=$(openssl x509 -in "$CLIENT_CERT_PEM" -noout -subject | sed 's/subject=//')
    
    # Create full PEM certificate for mTLSTrustedCert
    local full_cert_pem
    full_cert_pem=$(cat "$CLIENT_CERT_PEM")
    local cert_single_line
    cert_single_line=$(echo "$full_cert_pem" | tr '\n' ' ')
    
    local mtls_client_config
    mtls_client_config=$(cat <<EOF
{
  "_id": "$MTLS_CLIENT_ID",
  "coreOAuth2ClientConfig": {
    "status": {"inherited": false, "value": "Active"},
    "clientName": {"inherited": false, "value": ["$MTLS_CLIENT_NAME"]},
    "clientType": {"inherited": false, "value": "Confidential"},
    "scopes": {"inherited": false, "value": ["openid", "profile"]},
    "redirectionUris": {"inherited": false, "value": []}
  },
  "advancedOAuth2ClientConfig": {
    "tokenEndpointAuthMethod": {"inherited": false, "value": "self_signed_tls_client_auth"},
    "grantTypes": {"inherited": false, "value": ["client_credentials"]},
    "isConsentImplied": {"inherited": false, "value": true}
  },
  "signEncOAuth2ClientConfig": {
    "publicKeyLocation": {"inherited": false, "value": "x509"},
    "mTLSSubjectDN": {"inherited": false, "value": "$subject_dn"},
    "mTLSTrustedCert": {"inherited": false, "value": "$cert_single_line"}
  }
}
EOF
)
    
    response_file=$(mktemp)
    status=$(curl -s -X PUT \
        -o "$response_file" \
        -w "%{http_code}" \
        -H "accept: application/json" \
        -H "Content-Type: application/json" \
        -H "X-Requested-With: ForgeRock Identity Cloud Postman Collection" \
        -H "Cookie: iPlanetDirectoryPro=$admin_token" \
        -d "$mtls_client_config" \
        "${PINGAM_BASE_URL}/json/realms/root/realms/${REALM}/realm-config/agents/OAuth2Client/${MTLS_CLIENT_ID}")
    
    if [[ "$status" == "200" || "$status" == "201" ]]; then
        log_info "✓ mTLS OAuth client created successfully (HTTP $status)"
    else
        log_error "✗ Failed to create mTLS OAuth client (HTTP $status)"
    fi
    rm "$response_file"
    
    log_info "Client creation completed!"
}

################################################################################
# OAuth Client Testing Functions
################################################################################

# Function: test_oauth_clients
# Description: Tests both standard and mTLS OAuth client authentication by
#              attempting to obtain access tokens using client credentials flow
# Parameters: None
# Uses: CLIENT_ID, MTLS_CLIENT_ID, CLIENT_PASSWORD, REALM, PINGAM_BASE_URL, PINGAM_HTTPS_URL
test_oauth_clients() {
    log_info "Testing OAuth clients authentication..."
    echo >&2
    
    # Test standard OAuth client
    log_info "Testing standard OAuth client: $CLIENT_ID"
    log_info "→ Authentication method: client_secret_basic (HTTP Basic Auth)"
    log_info "→ Grant type: client_credentials"
    log_info "→ Endpoint: ${PINGAM_BASE_URL}/oauth2/realms/${REALM}/access_token"
    log_info "→ Credentials: ${CLIENT_ID}:${CLIENT_PASSWORD}"
    
    local auth_header
    auth_header=$(echo -n "${CLIENT_ID}:${CLIENT_PASSWORD}" | base64)
    
    local response
    response=$(curl -s \
        -X POST \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -H "Authorization: Basic ${auth_header}" \
        -d "grant_type=client_credentials" \
        -d "scope=openid" \
        "${PINGAM_BASE_URL}/oauth2/realms/${REALM}/access_token")
    
    local access_token
    if command -v jq &> /dev/null; then
        access_token=$(echo "$response" | jq -r '.access_token // empty')
    else
        access_token=$(echo "$response" | grep -o '"access_token":"[^"]*"' | cut -d'"' -f4)
    fi
    
    if [[ -n "$access_token" && "$access_token" != "null" ]]; then
        log_info "✓ Standard OAuth client authentication successful"
        log_info "✓ Access Token: $access_token"
    else
        log_error "✗ Standard OAuth client authentication failed"
        log_error "✗ Response: $response"
    fi
    
    echo >&2
    
    # Test mTLS OAuth client
    log_info "Testing mTLS OAuth client: $MTLS_CLIENT_ID"
    log_info "→ Authentication method: self_signed_tls_client_auth (mTLS with self-signed cert)"
    log_info "→ Grant type: client_credentials"
    log_info "→ Endpoint: ${PINGAM_HTTPS_URL}/oauth2/realms/${REALM}/access_token"
    log_info "→ Certificate: ${CLIENT_CERT_P12}"
    log_info "→ Subject DN: $(openssl x509 -in "$CLIENT_CERT_PEM" -noout -subject | sed 's/subject=//')"
    
    log_info "→ Attempting mTLS connection..."
    
    # Temporarily disable 'set -e' to handle curl failures gracefully
    set +e
    response=$(timeout 10 curl -s -k \
        -X POST \
        -H "Content-Type: application/x-www-form-urlencoded" \
        --cert-type P12 \
        --cert "${CLIENT_CERT_P12}:${P12_PASSWORD}" \
        -d "grant_type=client_credentials" \
        -d "client_id=${MTLS_CLIENT_ID}" \
        -d "scope=openid" \
        "${PINGAM_HTTPS_URL}/oauth2/realms/${REALM}/access_token" 2>&1)
    
    local curl_exit_code=$?
    # Re-enable 'set -e'
    set -e
    
    # Check if the curl command timed out or failed
    if [[ $curl_exit_code -eq 124 ]]; then
        log_error "✗ mTLS OAuth client authentication timed out (10 seconds)"
        log_error "✗ This likely indicates Tomcat mTLS is not configured correctly"
        log_error "✗ Please run option 4 to see Tomcat configuration instructions"
    elif [[ $curl_exit_code -ne 0 ]]; then
        log_error "✗ mTLS OAuth client authentication failed (curl exit code: $curl_exit_code)"
        
        # Provide specific error messages based on common curl exit codes
        case $curl_exit_code in
            7)
                log_error "✗ Connection refused - HTTPS endpoint not available"
                log_error "✗ Check if Tomcat is running on port 8443 with SSL enabled"
                ;;
            35|51|60)
                log_error "✗ SSL/TLS handshake failed"
                log_error "✗ This likely indicates Tomcat mTLS is not configured correctly"
                ;;
            58)
                log_error "✗ Client certificate problem"
                log_error "✗ Check certificate file: ${CLIENT_CERT_P12}"
                ;;
            *)
                log_error "✗ Curl error details: $response"
                ;;
        esac
        
        log_error "✗ Please run option 4 to see Tomcat configuration instructions"
    else
        if command -v jq &> /dev/null; then
            access_token=$(echo "$response" | jq -r '.access_token // empty')
        else
            access_token=$(echo "$response" | grep -o '"access_token":"[^"]*"' | cut -d'"' -f4)
        fi
        
        if [[ -n "$access_token" && "$access_token" != "null" ]]; then
            log_info "✓ mTLS OAuth client authentication successful"
            log_info "✓ Access Token: $access_token"
        else
            log_error "✗ mTLS OAuth client authentication failed"
            log_error "✗ Response: $response"
        fi
    fi
    
    echo >&2
    log_info "Client testing completed!"
}

################################################################################
# Main Function
################################################################################

# Function: main
# Description: Main entry point for the script - runs the interactive menu loop
# Parameters: None
# Handles: Interactive menu system only
main() {
    log_info "Starting PingAM OAuth client setup..."
    
    while true; do
        show_menu
        read -p "Please select an option (1-5): " choice
        
        case $choice in
            1)
                echo
                read -p "Are you sure you want to delete existing clients (clientcredsapp, mtlsclient)? (y/N): " confirm
                if [[ "$confirm" =~ ^[Yy]$ ]]; then
                    delete_existing_clients
                else
                    log_info "Deletion cancelled."
                fi
                ;;
            2)
                echo
                create_oauth_clients
                ;;
            3)
                echo
                test_oauth_clients
                ;;
            4)
                echo
                show_tomcat_instructions
                ;;
            5)
                log_info "Exiting..."
                exit 0
                ;;
            *)
                log_error "Invalid option. Please select 1-5."
                ;;
        esac
        
        echo
        read -p "Press Enter to continue..."
    done
}

main