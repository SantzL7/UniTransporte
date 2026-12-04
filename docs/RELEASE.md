# Build Android, assinatura e publicação

O workflow [release-android.yml](../.github/workflows/release-android.yml) gera APK e AAB de release com **assinatura própria**, Dart ofuscado, símbolos separados e SHA-256. A execução é manual. O campo `publish` controla a criação de uma nova GitHub Release; por padrão, somente artefatos para revisão são gerados. Uma release existente nunca é sobrescrita nem sua tag movida.

## Configuração necessária

No ambiente GitHub **android-release**, configure os secrets abaixo. Restrinja quem pode executar o workflow nesse ambiente. Nunca envie a keystore, suas senhas ou uma conta de serviço ao repositório.

| Secret | Conteúdo |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Keystore de distribuição codificada em base64 |
| `ANDROID_KEYSTORE_PASSWORD` | Senha do arquivo da keystore |
| `ANDROID_KEY_ALIAS` | Alias da chave de distribuição |
| `ANDROID_KEY_PASSWORD` | Senha da chave |
| `FIREBASE_CLOUD_CONFIG` | Apenas no build `cloud`: JSON dos `--dart-define` do piloto |
| `GOOGLE_SERVICES_JSON` | Apenas no build `cloud`: configuração Android do mesmo projeto Firebase |

A keystore precisa ser guardada com backup: atualizar um APK instalado exige a mesma chave. APKs antigos assinados com chave debug precisam ser desinstalados antes de instalar a nova assinatura; isso apaga os dados locais da demonstração. Faça o ensaio com a versão final.

Para criar uma chave local, use `keytool -genkeypair` e informe as senhas interativamente. Não as escreva na linha de comando ou num commit. O projeto também aceita `android/key.properties`, ignorado pelo Git, com `storeFile`, `storePassword`, `keyAlias` e `keyPassword`. `storeFile` deve ser um caminho absoluto. Alternativamente, defina `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD`. Sem esses valores o Gradle **recusa release**, em vez de assinar silenciosamente com a chave debug.

## Execução pelo GitHub Actions

1. Abra **Actions → Preparar release Android assinada → Run workflow** no commit que será apresentado.
2. Escolha `demo` ou `cloud`, uma versão semântica como `1.2.0` e um `build_number` inteiro maior que o anterior.
3. Deixe `publish=false` para revisar artefatos; use `publish=true` quando quiser publicá-los. A execução verifica testes, cobertura, regras e carga local antes de construir.
4. Confira a assinatura, o hash, o commit em `BUILD.txt` e instale o APK no aparelho da apresentação. O nome da release é `v<versão>-demo` ou `v<versão>` para cloud.
5. Guarde o artefato `symbols-...` junto da versão. Símbolos não são publicados na release e não contêm a keystore. Para investigar um stack trace Dart ofuscado, use `flutter symbolize -i stacktrace.txt -d <arquivo-de-símbolos>` correspondente à arquitetura e ao build.

O workflow falha se faltarem secrets, se cloud apontar a projeto `demo-`, se houver `RESET_DEMO=true`, se os projetos dos dois JSONs divergirem ou se a configuração do app contiver credencial privada. A chave web do Firebase identifica o projeto; a autorização vem das regras. Nenhuma conta de serviço é necessária para compilar.

## Build local

Depois de configurar a assinatura:

```powershell
flutter build apk --release --obfuscate --split-debug-info=build/symbols/apk --dart-define=DEMO_MODE=true
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/aab --dart-define=DEMO_MODE=true
```

Para o piloto, troque o `DEMO_MODE` por `--dart-define-from-file=firebase.piloto.env.json`, com `BACKEND=firebase`, `FIREBASE_ENV=cloud` e `DEMO_MODE=false`. Coloque o `google-services.json` correspondente em `android/app/`, fora do Git. Os plugins Google Services, Crashlytics e Performance são aplicados apenas quando esse arquivo existe; o APK local de demonstração não precisa dele.

O JSON do piloto usa os nomes de [config.dart](../lib/core/config.dart): `FIREBASE_PROJECT`, `FIREBASE_API_KEY`, `FIREBASE_ANDROID_APP_ID`, `FIREBASE_SENDER_ID` e, para web, `FIREBASE_WEB_APP_ID`/`FIREBASE_AUTH_DOMAIN`. `TELEMETRY=true` habilita a disponibilidade da instrumentação na nuvem, mas a coleta ainda depende do aceite opcional de cada pessoa no Perfil. `GOOGLE_SIGN_IN=true` habilita o provedor quando configurado no Firebase; Android pode precisar de `GOOGLE_SERVER_CLIENT_ID` e das impressões SHA da chave de release.

## O que está e não está comprovado

O pipeline e a recusa da chave debug são implementação. Uma release assinada só é comprovada por uma execução bem-sucedida com secrets reais, APK validado e instalação. Sem esses secrets não há release de distribuição para anunciar. Capturas do Firebase, janela com testadores e métricas do dispositivo continuam sendo evidências separadas: veja [EVIDENCIAS.md](EVIDENCIAS.md).

Referências: [assinatura Android no Flutter](https://docs.flutter.dev/deployment/android), [ofuscação e símbolos](https://docs.flutter.dev/deployment/obfuscate), [plugins oficiais Firebase](https://firebase.google.com/docs/android/setup).
