from azure.identity import DefaultAzureCredential
from azure.attestation import AttestationClient

# Authenticate with Azure
credential = DefaultAzureCredential()
attestation_url = "https://<your-aa-instance>.attest.azure.net"

client = AttestationClient(attestation_url, credential)

# Read the SEV-SNP quote
with open("report.bin", "rb") as f:
    quote = f.read()

# Perform attestation
response = client.attest_snp_enclave(quote)

# Check the result
if response.isv_enclave_quote_status == "OK":
    print("Quote validated successfully")
    print("MRENCLAVE:", response.isv_enclave_quote_body.mr_enclave)
else:
    print("Quote validation failed:", response.isv_enclave_quote_status)