# InventGlobal — MVP 0.1
Marketplace independente para conectar inventores, empresas e investidores. Next.js 15, TypeScript, Supabase Auth, PostgreSQL e Supabase Storage. Interface PT/EN/ES; o conteúdo cadastrado mantém o idioma original.

## Rodar agora (Windows, macOS, Linux)
1. Instale Node.js LTS (22 ou 24) e extraia o ZIP.
2. Abra o terminal na pasta InventGlobal.
3. Execute `npm ci` e `npm run dev`.
4. Abra http://localhost:3000. Sem variáveis Supabase, o sistema inicia em DEMO. Escolha um perfil no menu lateral. Dados fictícios são mantidos apenas durante a sessão da página; não use informações reais.
5. Para gerar prévia estática: no PowerShell, `$env:INVENTGLOBAL_STATIC_PREVIEW="1"; npm run build`. Remova variáveis Supabase antes. Em Bash: `INVENTGLOBAL_STATIC_PREVIEW=1 npm run build`. Sirva `out/` via servidor HTTP (não file://).

## Configuração real com Supabase
1. Crie projeto em https://supabase.com/dashboard. Use região adequada; guarde a senha do banco fora do código.
2. No SQL Editor, aplique uma única vez o arquivo integral `supabase/migrations/001_core.sql` em um projeto vazio. Verifique que as tabelas e o bucket privado vault foram criados.
3. Em Project Settings / API, copie a URL e a chave **anon/publishable**. Nunca coloque service_role, senha do banco ou outras chaves secretas no navegador.
4. Copie `.env.example` para `.env.local` e informe NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY. Reinicie o Next.js.
5. Em Authentication, habilite e-mail/senha, confirmação de e-mail e configure Site URL + URLs de redirecionamento autorizadas (localhost e domínio Vercel). Configure SMTP próprio antes de lançar publicamente. Recomenda-se senha forte, MFA e proteção contra abuso.
6. Cadastre seu usuário normalmente. Confirme o e-mail. Para promover **somente um usuário autorizado** a administrador, no SQL Editor, após identificar o UUID em Authentication > Users, execute:
   ```sql
   update public.profiles set role='admin' where id='UUID-DO-USUARIO';
   ```
   Não permita cadastro público como admin. A role do perfil não pode ser alterada por clientes. Nunca divulgue acesso do administrador.
7. Teste com contas separadas (inventor, empresa, investidor e admin) e dados inventados antes de habilitar usuários reais.

## Vercel
1. Crie um repositório Git privado contendo esta pasta (não inclua .env.local, node_modules, .next, out, .openai).
2. Na Vercel (https://vercel.com), importe o repositório, selecione Next.js e a pasta raiz com package.json. Build Command: npm run build. Install: npm ci. Não defina INVENTGLOBAL_STATIC_PREVIEW no ambiente real.
3. Em Settings > Environment Variables, registre os dois valores públicos Supabase. Configure em Preview e Production conforme necessário. Use projetos de banco distintos para teste e produção.
4. Faça Deploy. Adicione a URL final no Supabase Auth Site URL e Redirect URLs; configure domínio e HTTPS. Sem variáveis, a implantação fica em demonstração.
5. Faça os testes de segurança abaixo antes de divulgar a plataforma.

## Fluxos reais
- Inventor: cadastro, rascunho privado (somente resumo não confidencial), edição, solicitação de publicação quando pedido ou patente estiver informado, upload privado, recebimento de propostas e aprovação/revogação de acessos.
- Empresa/investidor: consulta de catálogo aprovado, proposta comercial, conversa com o titular, aceite v1 de confidencialidade, pedido de acesso e download autorizado.
- Administração: revisão de projetos enviados, aprovação/retirada, selo de verificação manual. Não tem acesso administrativo automático aos documentos e mensagens privados.
- Segurança: RLS nas seis tabelas; grants por coluna; papéis não editáveis pelos clientes; RPCs verificam partes e transições de estado; bucket privado com regra por proprietário e autorização; hash SHA-256 calculado no cliente para integridade. O hash não prova autoria nem é carimbo oficial. Download feito pela sessão autenticada, não por link público.
- Propostas não efetivam transferência de propriedade, investimento ou pagamento; negociações necessitam de contratos e diligência.

## Verificação antes de produção
Execute `npm run typecheck` e `npm run build`. Teste:
1. Usuário anônimo não vê rascunhos, perfis, propostas, mensagens, solicitações ou arquivos.
2. Inventor B não modifica projeto de A, nem se promove a admin, nem atribui selo a si mesmo.
3. Empresa A não vê proposta/mensagem da empresa B. Não consegue alterar partes ou aprovação.
4. Solicitação de publicação sem número oficial ou sem depósito é recusada, bem como publicar sem administrador.
5. Arquivo privado: inventor A envia PDF fictício; empresa B não acessa diretamente por path/API; após aceite e aprovação, B baixa; C continua negado. Após revogar, novo download B é negado (cópias anteriores não podem ser retiradas).
6. Teste invocação direta do REST e Storage com tokens dos diferentes usuários; não confie somente na interface.
7. Faça backup, restauração, varredura de uploads, revisão jurídica e teste de carga; configure retenção/logs, rate limits e alertas operacionais.
8. Verifique as traduções e acessibilidade, especialmente telas pequenas.

## Limites e próximas etapas
- MVP; não é solução de cofre auditada e não possui criptografia ponta a ponta. Supabase fornece transporte HTTPS e controles do provedor; validar requisitos organizacionais, LGPD, políticas de retenção e DPA.
- A migração inclui RLS e controle por papéis; deve ser executada e testada em instância Supabase real antes de receber invenções confidenciais. Não há credenciais no ZIP.
- A aceitação de confidencialidade v1 registra parte, versão e horário no banco, mas não substitui NDA com assinatura adequada e revisão jurídica. Não há certificação de titularidade automatizada, conexão com sistemas de depósitos ou proteção de patente própria.
- A central de patentes e o diretório usam links externos oficiais; não significam parceria. A Microsoft, por exemplo, não aceita ideias não solicitadas: https://www.microsoft.com/en-us/legal/terms-of-use.
- Os planos são ilustrativos. Sem cobrança, comissão automática, escrow ou crowdfunding; no Brasil, oferta pública de valores mobiliários depende das regras CVM. Fonte: https://conteudo.cvm.gov.br/legislacao/resolucoes/resol088.html.
- Radar faz recomendação por categoria, sem IA generativa. Para futura IA, usar endpoint servidor com autenticação, quota, validação e consentimento; enviar apenas resumo público, nunca arquivo privado sem revisão e autorização específica.
- Não há chat em tempo real, e-mail transacional de proposta, diligência de identidade, MFA obrigatório, antivírus de arquivos, exclusão automatizada de conta, assinatura avançada, auditoria de cada download, termos finais ou moderação automatizada. Recarregue os módulos para sincronizar.
- Catálogo demonstra projetos e valores inventados, sem patentes reais. Dados não persistem no modo demo.
- Nome InventGlobal provisório; validar marca e domínio.

### Teste automatizado local de RLS
Para reproduzir o teste com PostgreSQL emulado: execute `npm install --no-save --package-lock=false @electric-sql/pglite` e `node tests/rls-smoke.mjs`. Ele cria esquemas auth/storage mínimos, aplica a migration e testa isolamento de contas, proibição de escalada de privilégios e publicação direta, propostas privadas e aprovação/revogação de arquivos. Não substitui teste de integração no Supabase real.
