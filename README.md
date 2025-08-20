# PingAM OAuth Client Setup with mTLS Authentication

A comprehensive bash script for setting up and testing OAuth clients in PingAM with support for both standard client credentials authentication and mutual TLS (mTLS) authentication.

## Author
**Mark Nienaber**  
Date: 2025-08-20  
Version: 1.0

## Overview

This project provides an automated solution for:
- Creating and managing OAuth clients in PingAM
- Generating self-signed certificates for mTLS authentication
- Creating truststores for Tomcat mTLS configuration
- Testing both standard and mTLS OAuth client authentication
- Providing Tomcat configuration instructions

## Features

### OAuth Client Types Supported
1. **Standard OAuth Client** (`clientcredsapp`)
   - Authentication method: `client_secret_basic` (HTTP Basic Auth)
   - Grant type: `client_credentials`
   - Uses username/password authentication

2. **mTLS OAuth Client** (`mtlsclient`)
   - Authentication method: `self_signed_tls_client_auth`
   - Grant type: `client_credentials`
   - Uses mutual TLS with self-signed certificates

### Capabilities
- ✅ Certificate generation (private key, self-signed certificate, PKCS#12 bundle)
- ✅ Truststore creation for Tomcat
- ✅ OAuth client creation in PingAM
- ✅ Authentication testing with timeout handling
- ✅ Detailed error reporting and troubleshooting
- ✅ Interactive menu-driven interface

## Prerequisites

### Required Tools
- **openssl** - For certificate generation
- **keytool** - For truststore creation (Java JDK required)
- **curl** - For HTTP/HTTPS requests to PingAM
- **jq** (optional) - For JSON response formatting

### PingAM Configuration
- PingAM instance running and accessible
- Admin credentials (default: `amadmin`/`password`)
- HTTP endpoint: `http://am.example.com:8081/am`
- HTTPS endpoint: `https://am.example.com:8443/am` (for mTLS testing)

### Environment Variables (Optional)
```bash
export PINGAM_ADMIN_USER="amadmin"
export PINGAM_ADMIN_PASSWORD="password"
```

## Installation

1. Clone or download the script:
   ```bash
   git clone <repository-url>
   cd pingam_mtlsclientauth
   ```

2. Make the script executable:
   ```bash
   chmod +x setup-pingam-oauth-client.sh
   ```

3. Ensure prerequisites are installed:
   ```bash
   # Check required tools
   which openssl keytool curl
   
   # Optional: Install jq for better JSON formatting
   # macOS: brew install jq
   # Ubuntu: sudo apt-get install jq
   ```

## Usage

### Interactive Menu
Run the script to access the interactive menu:

```bash
./setup-pingam-oauth-client.sh
```

### Menu Options

```
PingAM OAuth Client Management
==============================
1. Delete existing clients (clientcredsapp, mtlsclient)
2. Generate certificates and create OAuth clients
3. Test OAuth clients authentication
4. Show Tomcat configuration instructions
5. Exit
```

#### Option 1: Delete Existing Clients
- Removes both `clientcredsapp` and `mtlsclient` from PingAM
- Requires confirmation before deletion
- Useful for cleanup or starting fresh

#### Option 2: Generate Certificates and Create OAuth Clients
Complete setup process:
1. **Prerequisites check** - Verifies required tools
2. **Certificate generation** - Creates self-signed certificates
3. **Truststore creation** - Builds PKCS#12 truststore for Tomcat
4. **Client creation** - Registers both OAuth clients in PingAM
5. **Configuration display** - Shows Tomcat setup instructions

#### Option 3: Test OAuth Clients Authentication
Tests both authentication methods:
- **Standard client**: HTTP Basic Auth with client credentials
- **mTLS client**: Mutual TLS with self-signed certificate
- Includes 10-second timeout and detailed error reporting

#### Option 4: Show Tomcat Configuration Instructions
Displays detailed Tomcat SSL connector configuration for mTLS support.

## Generated Files

### Certificates and Keys
```
key/
├── new-client-cert.pem     # Client certificate (PEM format)
├── new-client-key.pem      # Private key (PEM format)
├── new-client-cert.p12     # PKCS#12 bundle (password: "password")
└── trustedclients.p12      # Truststore for Tomcat (password: "changeit")
```

### File Descriptions
- **`new-client-cert.pem`** - Self-signed certificate for mTLS authentication
- **`new-client-key.pem`** - Private key corresponding to the certificate
- **`new-client-cert.p12`** - PKCS#12 bundle containing certificate and private key
- **`trustedclients.p12`** - Truststore containing the client certificate for Tomcat

## Tomcat Configuration

### SSL Connector Configuration
Add this connector to your Tomcat `server.xml`:

```xml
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
```

### Setup Steps
1. Copy truststore to Tomcat:
   ```bash
   cp ./key/trustedclients.p12 $TOMCAT_HOME/conf/
   ```

2. Update `server.xml` with the SSL connector configuration

3. Restart Tomcat to apply changes

## Certificate Details

### Generated Certificate Properties
- **Subject DN**: `C=US, ST=California, L=San Francisco, O=Test Org, OU=IT, CN=mtlsclient`
- **Validity**: 365 days
- **Key Size**: 2048 bits RSA
- **Format**: X.509 self-signed certificate

### Security Considerations
- Uses self-signed certificates (suitable for development/testing)
- For production, use certificates signed by a trusted CA
- PKCS#12 bundle password: `password` (change for production)
- Truststore password: `changeit` (change for production)

## OAuth Client Configurations

### Standard OAuth Client (`clientcredsapp`)
```json
{
  "coreOAuth2ClientConfig": {
    "clientType": "Confidential",
    "scopes": ["openid"],
    "clientName": ["clientcredsapp"]
  },
  "advancedOAuth2ClientConfig": {
    "grantTypes": ["client_credentials"],
    "tokenEndpointAuthMethod": "client_secret_basic"
  }
}
```

### mTLS OAuth Client (`mtlsclient`)
```json
{
  "coreOAuth2ClientConfig": {
    "clientType": "Confidential",
    "scopes": ["openid", "profile"],
    "clientName": ["mtlsclient"]
  },
  "advancedOAuth2ClientConfig": {
    "grantTypes": ["client_credentials"],
    "tokenEndpointAuthMethod": "self_signed_tls_client_auth"
  },
  "signEncOAuth2ClientConfig": {
    "publicKeyLocation": "x509",
    "mTLSSubjectDN": "C=US, ST=California, L=San Francisco, O=Test Org, OU=IT, CN=mtlsclient"
  }
}
```

## Testing and Troubleshooting

### Successful Test Output
```
[INFO] Testing standard OAuth client: clientcredsapp
[INFO] ✓ Standard OAuth client authentication successful
[INFO] ✓ Access Token: eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9...

[INFO] Testing mTLS OAuth client: mtlsclient
[INFO] ✓ mTLS OAuth client authentication successful
[INFO] ✓ Access Token: eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9...
```

### Common Error Scenarios

#### Connection Refused (Exit Code 7)
```
[ERROR] ✗ Connection refused - HTTPS endpoint not available
[ERROR] ✗ Check if Tomcat is running on port 8443 with SSL enabled
```
**Solution**: Ensure Tomcat is running with SSL enabled on port 8443

#### SSL/TLS Handshake Failed (Exit Codes 35, 51, 60)
```
[ERROR] ✗ SSL/TLS handshake failed
[ERROR] ✗ This likely indicates Tomcat mTLS is not configured correctly
```
**Solution**: Check Tomcat SSL connector configuration and truststore setup

#### Timeout (Exit Code 124)
```
[ERROR] ✗ mTLS OAuth client authentication timed out (10 seconds)
[ERROR] ✗ This likely indicates Tomcat mTLS is not configured correctly
```
**Solution**: Verify Tomcat mTLS configuration and network connectivity

#### Client Certificate Problem (Exit Code 58)
```
[ERROR] ✗ Client certificate problem
[ERROR] ✗ Check certificate file: ./key/new-client-cert.p12
```
**Solution**: Regenerate certificates using option 2

## Configuration Parameters

### Default Values
```bash
PINGAM_BASE_URL="http://am.example.com:8081/am"
PINGAM_HTTPS_URL="https://am.example.com:8443/am"
REALM="alpha"
CLIENT_ID="clientcredsapp"
CLIENT_PASSWORD="password"
MTLS_CLIENT_ID="mtlsclient"
P12_PASSWORD="password"
ADMIN_USERNAME="amadmin"  # Can be overridden with PINGAM_ADMIN_USER
ADMIN_PASSWORD="password"  # Can be overridden with PINGAM_ADMIN_PASSWORD
```

### Customization
To customize these values, edit the script variables or set environment variables:
```bash
export PINGAM_ADMIN_USER="your-admin-user"
export PINGAM_ADMIN_PASSWORD="your-admin-password"
./setup-pingam-oauth-client.sh
```

## Limitations

- Uses self-signed certificates (not suitable for production without modification)
- Hard-coded certificate subject DN
- Fixed certificate validity period (365 days)
- Limited to specific PingAM endpoints and realm configuration

## License

This project is provided as-is for educational and development purposes.

## Support

For issues or questions:
1. Check the troubleshooting section above
2. Review PingAM documentation
3. Verify Tomcat SSL configuration
4. Check prerequisite tool installations

---

**Note**: This script is designed for development and testing environments. For production use, implement proper certificate management, security practices, and error handling according to your organization's requirements.