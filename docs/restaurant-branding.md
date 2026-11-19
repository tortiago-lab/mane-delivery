# Identidade do cardápio por restaurante

No painel do restaurante, abra **Ajustes → Identidade visual → Cor do cardápio**.
Escolha uma cor ou informe um HEX completo (ex.: `#284536`) e salve as alterações.
Logo, capa e banners continuam usando os campos e imagens já cadastrados.

A cor é opcional e fica no documento `restaurantes/{restaurantId}`, no campo
`menuBrandColor`. O cliente aceita HEX RGB de seis dígitos, com ou sem `#`.
O painel salva `#RRGGBB`. Valores ausentes ou inválidos mantêm as cores padrão do Mané;
**Usar padrão Mané** salva `null` e restaura esse comportamento.
Não há migração nem escolha automática de cores para as lojas existentes.

O refinamento visual valoriza o logo completo sobre uma moldura clara, alinha
cabeçalho e conteúdo e usa cartões mais leves. Os banners do carrossel são exibidos inteiros,
e a grade acomoda texto ampliado. Os dados e ações do pedido são preservados.

A personalização é local ao cardápio, detalhes do produto e carrinho. A plataforma,
checkout e provedores de pagamento mantêm seus temas e fluxos anteriores.
O cliente escolhe texto claro ou escuro nos botões e ajusta a cor de textos em
fundos brancos para preservar o contraste. Os preços e regras de compra não mudam.

## Verificação

Com o Flutter SDK e as dependências disponíveis, execute no cliente:

```sh
flutter analyze
flutter test test/restaurant_menu_branding_test.dart test/restaurant_header_branding_test.dart test/restaurant_product_branding_test.dart test/restaurant_summary_test.dart test/mobile_rendering_test.dart
```

No painel:

```sh
flutter analyze
flutter test test/menu_brand_color_test.dart
```

Confira duas lojas com cores diferentes e uma sem cor, no celular e no computador.
Verifique logo, capa, banners, filtro, adicionais obrigatórios, edição de item,
quantidade e totais. Testes automatizados novos usam dados locais, sem Firestore.
