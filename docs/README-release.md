# Izify

Temas e plugins para o Spotify Desktop no Windows. Inclui Kuromi, Gaara,
personalização de cores, letras e controles, além do painel de plugins.

## Instalar no seu PC

1. Extraia **todo o ZIP** para uma pasta.
2. Abra **instalar.bat** com sua conta normal do Windows.
3. Se o Spotify da Microsoft Store estiver instalado, digite **S** ou **Y** e
   pressione Enter para autorizar a remoção só na sua conta. Pressionar Enter
   sem digitar nada mantém o app da Store. Nesse caso, o Izify só continua se
   você já tiver o Desktop e o app da Store estiver fechado.
4. Aguarde o Spotify Desktop reiniciar e entre na sua conta, se necessário.

O Izify aproveita o Spotify Desktop já instalado. Se ele faltar, baixa o
[instalador oficial](https://www.spotify.com/br-pt/download/windows/), verifica
a assinatura da Spotify AB e inicia a instalação. Você pode perder configurações
locais e downloads offline ao remover a versão da Store. A verificação acontece
antes da remoção. Se a instalação falhar depois, conclua a instalação do Desktop
e abra **instalar.bat** novamente.

O Izify fica em `%LOCALAPPDATA%\Izify`. Use o atalho do Spotify na área de trabalho
ou no menu Iniciar. Também é possível instalar pelo PowerShell dentro desta pasta.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

Para autorizar a remoção da versão da Store sem a pergunta, use
`.\instalar.bat -RemoveStoreSpotify`. A opção `-NoAutoStart` pula a instalação
do Spotify, a configuração de atalhos e a inicialização automática.

O pacote não inclui contas, preferências ou backups de quem o publicou.
O launcher é compilado no seu PC com o .NET do Windows.

## Marcadores e desempenho

Em **Style → Player**, ajuste os marcadores de tempo, letras e volume separadamente.
Com o tema Spotify, trocar o marcador mantém as cores, fontes e dimensões originais.
O marcador de letras acompanha a linha ativa nas letras sincronizadas.

As otimizações funcionam no modo normal. O painel carrega na primeira abertura e as
decorações das letras se sincronizam quando a janela volta a ficar visível.
Use o atalho configurado pelo Izify para que o monitor se conecte ao abrir o Spotify.

O monitor em C# mantém a conexão local enquanto não há tarefas.
O PowerShell encerra após a inicialização e volta para atualizações, tarefas pendentes
e recargas do Spotify. Se a conexão nativa falhar repetidamente, o monitor volta ao
modo PowerShell.

Na versão 2.5.3, o Izify descarta os controles do menu após três minutos fechado.
Com o Spotify oculto, esse prazo pode cair para 30 segundos se o consumo de memória
crescer de forma persistente ou o Windows estiver com pouca RAM disponível.
O Izify conserva a aba, os rascunhos e o histórico de desfazer. Também solta as
referências a letras e decorações removidas. Isso funciona no modo normal, sem
recarregar o Spotify, limpar o cache ou desligar efeitos. Se já tinha o monitor
em C# da 2.5.2, execute o instalador atualizado para substituir o executável.

## Atualizar o Izify

Para receber avisos, instale a versão 2.5.0 ou posterior. Com o Spotify aberto,
o Izify consulta o GitHub ao iniciar e a cada seis horas. **Update** instala a
versão indicada e recarrega o painel. Mantenha o Spotify aberto até terminar.
As preferências e os plugins são preservados. **Ignore** dispensa só essa versão.
Use **Advanced → Check** para verificar de novo, inclusive depois de ignorar.

## Personalizar

Em **Style → Player**, escolha os marcadores de reprodução e volume. A prévia
mostra o tamanho, as cores e a espessura das barras. Use **Upload image** para
escolher uma imagem do PC. GIFs usam apenas um quadro.

Em **Background**, escolha um fundo rápido ou envie uma imagem. Clique no valor
de um controle para restaurar o padrão. As setas no topo desfazem e refazem até
20 alterações visuais. O modo **Light mode** reduz os efeitos e oculta o fundo.

Use o botão do Izify na barra superior. Gaara oferece atmosferas de Sunagakure,
selo 愛, cabaça no volume e foco nas letras. O tema Spotify restaura a aparência
nativa. Kuromi inclui suas artes, ícones e marcadores de letras.

## Desenvolver e gerar outra build

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 -Watch
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

Use `-Watch` com `run.ps1` para acompanhar alterações no código.
O projeto usa PowerShell 5.1 e .NET do Windows, sem Node ou Python.

Para preparar uma nova distribuição, abra **preparar-github.bat**. Ele cria uma
pasta nova em `release/`, uma build em `dist/izify.bundle.js` dentro do pacote,
um manifesto de hashes e um ZIP. O projeto e suas preferências ficam intactos.

## Publicar no GitHub

Para avisar os usuários, aumente o número em `VERSION` no formato `2.5.1` e
publique esse arquivo junto com o código correspondente na branch `main`.
O verificador usa a mesma revisão para consultar a versão e baixar os arquivos.

Faça o commit a partir da raiz do projeto. Mantenha `release/`, `dist/`,
`release-manifest.json` e os arquivos ZIP fora do Git. O instalador usa os
arquivos-fonte da branch `main`. Para distribuir o ZIP, anexe-o a uma versão
no GitHub Releases.

O comando abaixo instala a versão publicada em `realkayo/izify` na branch `main`.

```powershell
irm https://raw.githubusercontent.com/realkayo/izify/main/install.ps1 | iex
```

## Testar e desinstalar

Os testes simulam o Spotify em pastas isoladas.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\release.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\installer.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\spotify-setup.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\updates.ps1
```

Use `izify uninstall` para remover o Izify e restaurar os atalhos. O Spotify
Desktop permanece instalado. A versão da Store não é reinstalada.
Se houver erro, envie a mensagem completa exibida na janela. Evite compartilhar
pastas do Spotify ou o conteúdo da sua instalação em AppData.
