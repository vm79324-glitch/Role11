# Bora, Uruguaiana!

O guia de rolês, eventos, estabelecimentos e pontos turísticos de Uruguaiana/RS.

**Do mate na beira do rio à rima na praça: a cidade inteira, em um rolê só.**

## O que o aplicativo reúne

- **Rolês e eventos** — passeio de bicicleta, encontro de jovens, encontro de rimas, curso de qualificação, palestra no Teatro Rosalina e mais, com filtro por tipo e contagem de quantas pessoas irão.
- **Estabelecimentos** — separados em durante o dia, à noite e de madrugada, sempre com horário de funcionamento.
- **Pontos turísticos** e **arredores que valem a estrada** — com botões "Vou ir" e "Tenho interesse".
- **Mapa da cidade**.
- **Anunciar** um rolê ou evento por R$ 5; empresas têm mensalidade com desconto.
- **Conta** de pessoa física ou empresa.

Tudo organizado por dia, noite e madrugada, com visual jovem e fácil de usar no celular, sem chat em grupo.

## Estado do projeto

Primeira versão instalável (PWA) em construção e em etapa de teste. Nesta etapa os rolês, estabelecimentos e contagens são exemplos rotulados e nada é cobrado: anunciar por R$ 5 e a mensalidade de empresa ainda são demonstração, sem Pix real. O login com Google já funciona para contas autorizadas nesta etapa de teste; dados reais de rolês e pagamento entram nas próximas etapas.

## Privacidade e segurança nesta etapa

- Nenhuma senha própria, documento ou pagamento é pedido.
- Entrar com Google usa nome e e-mail da conta Google só para criar e reconhecer a conta no aplicativo.
- O e-mail digitado no formulário local da tela de conta é conferido, mas não fica guardado.
- Marcações, anúncios de exemplo e nome salvo ficam só no aparelho e podem ser apagados no próprio aplicativo, na seção “Privacidade e segurança”.
- Regras completas: [Política de privacidade](privacidade.html) e [Termos e regras](termos.html).
- Nenhuma senha, chave ou segredo fica neste repositório. Para relatar um problema, veja [SECURITY.md](SECURITY.md).

## Como testar

Sirva esta pasta com qualquer servidor de arquivos estáticos e abra no navegador do celular ou do computador:

```bash
python3 -m http.server 8000
```

Depois acesse `http://localhost:8000`. No celular, o navegador oferece instalar o aplicativo na tela inicial.
