import { execFileSync } from 'node:child_process';
import { X509Certificate } from 'node:crypto';

// A senha é obtida do ambiente pelo keytool, sem ir para argv ou para o log.
const output = execFileSync('keytool', ['-list', '-rfc', '-keystore', process.env.ANDROID_KEYSTORE_PATH,
  '-alias', process.env.ANDROID_KEY_ALIAS, '-storepass:env', 'ANDROID_KEYSTORE_PASSWORD'],
{ encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const pem = output.match(/-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/);
if (!pem) throw new Error('A keystore não contém certificado da chave solicitada.');
const certificate = new X509Certificate(pem[0]);
if (/CN\s*=\s*Android Debug/i.test(certificate.subject)) throw new Error('Certificado Android Debug recusado. Configure uma chave própria de distribuição.');
if (new Date(certificate.validTo) <= new Date()) throw new Error('O certificado de distribuição expirou.');
console.log('Certificado de distribuição válido; certificado Android Debug não foi aceito.');
