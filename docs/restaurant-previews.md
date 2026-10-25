# Prévias de restaurantes no Firebase Spark

O Firebase Hosting serve arquivos estáticos antes de aplicar o rewrite da SPA.
O gerador cria `build/web/restaurante/<ID_DO_DOCUMENTO>` (HTML sem extensão),
que responde na URL existente, sem redirecionar nem alterar a navegação Flutter.
O header de Hosting declara `text/html`. O arquivo contém o mesmo bootstrap
Flutter e `<base href="/">`, além dos metadados individuais já no HTML inicial.
Robôs sociais não precisam executar JavaScript. A home `index.html` não é alterada.
Não há Functions, App Hosting, Cloud Run ou serviço de renderização externo.
As Functions já existentes nos repositórios não são usadas por esta solução.

## Dados

A leitura é feita na coleção pública `restaurantes` do projeto `pede-ai-floripa`,
via API REST, durante a preparação do deploy. As regras atuais permitem leitura
pública dessa coleção; não é preciso mudar regras ou adicionar chaves privadas.
A consulta usa projeção apenas dos campos necessários e percorre todas as páginas.
As leituras consomem a cota Firestore do projeto; não são repetidas por visitante.

- URL: ID do documento, exatamente como o Flutter usa `restaurantes.doc(id)`.
  Não é criado um slug a partir do nome nem utilizado um link intermediário.
- Nome: `name`, depois `restaurantName`.
- Descrição: `description`, com texto padrão se estiver vazia.
- Imagem: primeira URL HTTPS válida em `logoUrl`, `profileImageUrl`, `image`, `imageUrl`.
  Sem imagem válida, usa `/favicon.png` do domínio configurado.
- Apenas metadados públicos são incluídos no HTML. Textos são escapados.
- URLs de imagem devem ser públicas, sem login, acessíveis aos robôs e preferencialmente
  JPEG/PNG. O gerador valida a URL, não o conteúdo ou disponibilidade da imagem.

## Publicar

Requisitos: Flutter compatível com o projeto, Node 24 e Firebase CLI disponível
com acesso ao projeto. Não inclua credenciais em arquivos versionados.
Na raiz `mane-delivery`:

```sh
firebase deploy --project pede-ai-floripa --only hosting:cliente
```

O hook `hosting.predeploy` instala as dependências com lockfile, compila o Flutter
e executa `node scripts/restaurant-previews.mjs`. Se qualquer etapa falhar,
o deploy é interrompido. Não é necessário executar o build manualmente.
Nunca faça deploy de `functions` para implementar as prévias.

Para inspecionar a saída antes de publicar:

```sh
node scripts/restaurant-previews.mjs
```

O domínio padrão é `https://manedeliveryapp.com.br`, o mesmo que o aplicativo
já usa para compartilhar restaurantes. Para publicar com outro domínio canônico,
defina `PREVIEW_SITE_ORIGIN=https://seu-dominio` na geração/deploy.
`PREVIEW_FIREBASE_PROJECT` permite selecionar outro projeto com a mesma estrutura.
Os metadados são estáticos: a origem escolhida deve ser a usada nos links compartilhados.

## Atualização e limites

Alterações no painel continuam sendo salvas normalmente no Firestore e aparecem
no aplicativo pelo fluxo atual. Para atualizar o HTML das prévias ou incluir um
novo restaurante, execute novamente a geração e publique o Hosting. Isso é
necessário: o Hosting estático no Spark não consulta Firestore por requisição e
não oferece trigger de deploy após uma gravação. Esta implementação automatiza
as prévias de todos os documentos presentes no momento do deploy, não promete
sincronização imediata após alterações. Não há mudanças no painel do restaurante.

A geração substitui somente seu diretório de saída `build/web/restaurante`,
removendo páginas de documentos excluídos. URLs desconhecidas continuam usando
o fallback SPA existente. O Hosting revalida os HTMLs, mas WhatsApp/Facebook
mantêm caches próprios. Após atualizar, use o Facebook Sharing Debugger para
solicitar nova coleta; a atualização em cada rede não é garantida imediatamente.
Use URLs de imagem versionadas quando substituir o conteúdo de uma logo.

## Verificação depois do deploy

```sh
node scripts/verify-restaurant-preview.mjs https://manedeliveryapp.com.br/restaurante/caseirinhos-da-tai
curl --fail -i https://manedeliveryapp.com.br/restaurante/caseirinhos-da-tai
curl --fail https://manedeliveryapp.com.br/
```

No primeiro resultado, confirmar HTTP 200 sem redirecionamento, `Content-Type:
text/html`, título do Caseirinhos, sua descrição, imagem e `og:url` exato.
Abrir essa URL em navegador e confirmar o mesmo restaurante no Flutter.
Repetir com outro restaurante. Na home, confirmar a identidade original do Mané.
Testar também a imagem com acesso público e compartilhar nas redes desejadas.

## Validação realizada neste ambiente

Os quatro testes Node passam, incluindo paginação, substituição de metadados,
escape de conteúdo, repetição da geração e preservação da saída em falha de rede.
Na investigação posterior, a leitura real do Firestore funcionou com o proxy
da máquina (`NODE_USE_ENV_PROXY=1` no Node 24). O Caseirinhos tem `logoUrl`,
`profileImageUrl` e `imageUrl` apontando para sua foto no Cloudinary.
A validação real de renderização está registrada no relatório da tarefa.
O build Flutter e o deploy não foram executados aqui. As consultas aos domínios
públicos do Hosting continuam bloqueadas pelo proxy HTTP 403 nesta máquina;
isso não é uma resposta da aplicação e não comprova que o deploy está errado.
Execute o verificador acima na máquina de publicação. Somente se ele passar
é possível investigar o cache das redes como causa da prévia antiga.

No hook do Firebase CLI, usamos `flutter build web` sem `--base-href /`: o
build usa a raiz `/` por padrão, e isso evita que o runner do Windows converta
o argumento `/` em uma barra invertida. O gerador verifica o base href da saída.
