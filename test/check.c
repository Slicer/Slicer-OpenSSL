#include <stdio.h>
#include <string.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/ssl.h>

int main(void)
{
  static const char expected[] = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
  unsigned char digest[EVP_MAX_MD_SIZE];
  unsigned int length = 0;
  char hex[2 * EVP_MAX_MD_SIZE + 1];
  unsigned int i;
  SSL_CTX* context;

  printf("%s\n", OpenSSL_version(OPENSSL_VERSION));
  if (!EVP_Digest("abc", 3, digest, &length, EVP_sha256(), NULL))
  {
    printf("EVP_Digest failed\n");
    return 1;
  }
  for (i = 0; i < length; ++i)
  {
    sprintf(hex + 2 * i, "%02x", digest[i]);
  }
  if (strcmp(hex, expected) != 0)
  {
    printf("Wrong SHA-256: %s\n", hex);
    return 1;
  }
  context = SSL_CTX_new(TLS_client_method());
  if (!context)
  {
    printf("SSL_CTX_new failed\n");
    return 1;
  }
  SSL_CTX_free(context);
  printf("SHA-256 and TLS context OK\n");
  return 0;
}
