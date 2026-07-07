# virtualizor-vnc-guard

[English](README.md) • **Português**

`virtualizor-vnc-guard` é uma camada de auto-correção de VNC para clusters Proxmox gerenciados pelo Virtualizor.

Ele corrige o cenário comum em que a VM sobe ou migra com sucesso, mas o console do Virtualizor / noVNC para de funcionar porque o processo QEMU no node de destino ficou sem o listener TCP VNC esperado e/ou sem a senha VNC aplicada em runtime.

## O que ele resolve

Em ambientes afetados, o Virtualizor mantém o estado correto do VNC no banco, mas o processo QEMU em execução nem sempre reflete esse estado após boot, restart ou live migration.

Sintomas típicos:

- o painel admin do Virtualizor mostra VNC ativo, mas o console falha
- o console do cliente no WHMCS abre e depois cai com erro de autenticação
- após migration, a VM está no node certo, mas a validação de senha do VNC quebra
- `qm pending <vmid>` mostra os `args` corretos, mas o runtime atual ainda não tem um display VNC utilizável

## Como funciona

O projeto tem duas partes:

1. `virtualizor-vnc-export` roda no master do Virtualizor e exporta os metadados de VNC do banco do Virtualizor para um JSON compartilhado em PMXCFS.
2. `virtualizor-vnc-guard` roda em todos os nodes Proxmox e reconcilia continuamente o estado de runtime das VMs locais com VNC habilitado.

Para cada VM local, o guard:

- lê o mapa VNC compartilhado em `/etc/pve/priv/virtualizor-vnc-map.json`
- verifica se a VM deveria estar com VNC ativo
- reconcilia o `qm set --args` quando a config não tem a definição VNC esperada
- restaura o listener TCP VNC em runtime via QMP `display-update`
- descobre o alias real do display no HMP com `info vnc`
- reaplica a senha VNC via HMP `set_password vnc ... -d <alias>`
- reage de forma agressiva por uma janela curta após boot ou migration para fechar a corrida rapidamente

## Por que usa QMP e HMP

- QMP é usado para restaurar ou expor o listener TCP VNC em runtime.
- HMP é usado para aplicar a senha VNC, porque em runtimes migrados o alias do display nem sempre é `vncX`; em alguns casos ele aparece como `default`, então o guard resolve primeiro o alias ativo com `info vnc`.

Esse detalhe é importante. Reaplicar a senha no nome errado do display pode falhar mesmo quando o VNC já está ativo.

## Requisitos

- cluster Proxmox VE com PMXCFS funcionando corretamente
- Virtualizor usando MySQL no master
- acesso root no master e em todos os nodes Proxmox
- mapeamento de VMID compatível com `vmid = vpsid + 1000`

Se o teu ambiente usa outro offset de VMID, ajusta `VIRT_VMID_OFFSET`.

## Estrutura do repositório

- `bin/virtualizor-vnc-export`
  Exporta os metadados de VNC do Virtualizor para o JSON compartilhado no PMXCFS.
- `bin/virtualizor-vnc-guard`
  Corrige drift de config no Proxmox/QEMU e o estado VNC em runtime em cada node.
- `systemd/virtualizor-vnc-export.service`
  Serviço oneshot do exportador para o master.
- `systemd/virtualizor-vnc-export.timer`
  Atualiza periodicamente o mapa VNC compartilhado.
- `systemd/virtualizor-vnc-guard.service`
  Daemon contínuo do guard em cada node do cluster.
- `env/virtualizor-vnc-export.env.example`
  Exemplo de arquivo de ambiente do exportador.
- `scripts/install-master.sh`
  Instala exportador e guard no master do Virtualizor.
- `scripts/install-node.sh`
  Instala apenas o guard em um node Proxmox.

## Instalação

### Master

1. Copia ou adapta `env/virtualizor-vnc-export.env.example` para:

```bash
/etc/default/virtualizor-vnc-export
```

2. Revisa pelo menos:

- `VIRT_MYSQL_BIN`
- `VIRT_MYSQL_USER`
- `VIRT_MYSQL_PASSWORD`
- `VIRT_MYSQL_DB`
- `VIRT_VMID_OFFSET`
- `VIRT_VNC_MAP_PATH`

3. Executa:

```bash
./scripts/install-master.sh
```

`VIRT_MYSQL_BIN` é opcional. Se não for definido, o exportador tenta primeiro `/usr/local/emps/bin/mysql` e depois `mysql` no `PATH`.

### Demais nodes Proxmox

Executa em cada node:

```bash
./scripts/install-node.sh
```

## Ajustes de runtime

O guard aceita estas variáveis de ambiente:

- `VIRT_GUARD_LOOP_INTERVAL`
  Intervalo principal de polling em segundos. Padrão: `2`
- `VIRT_GUARD_CONFIG_RECONCILE_INTERVAL`
  Frequência com que o guard revisita `qm config` / `qm pending`. Padrão: `60`
- `VIRT_GUARD_PASSWORD_REFRESH_INTERVAL`
  Frequência de reaplicação da senha fora da janela agressiva de migration. Padrão: `5`
- `VIRT_GUARD_MIGRATION_GRACE_WINDOW`
  Janela curta de refresh agressivo após boot ou migration. Padrão: `20`
- `VIRT_VNC_MAP_PATH`
  Caminho do arquivo compartilhado com os metadados VNC. Padrão: `/etc/pve/priv/virtualizor-vnc-map.json`

## Notas de segurança

- O JSON compartilhado contém senhas VNC em plaintext porque o Virtualizor já as armazena assim.
- Mantém esse mapa em `/etc/pve/priv` ou em outro local restrito a root.
- O arquivo de ambiente de exemplo usa apenas placeholders e deve ser ajustado localmente antes do uso.

## Observações operacionais

- O JSON compartilhado contém as senhas VNC em plaintext porque o próprio Virtualizor já as armazena assim.
- Por isso o mapa fica em `/etc/pve/priv` e deve continuar restrito a root.
- Este projeto não altera o Virtualizor internamente; ele corrige o estado do Proxmox/QEMU ao redor dele.
- Se `qm pending` mostra os `args` VNC corretos, mas a VM em runtime ainda está quebrada, o guard deve reparar o runtime sem exigir reboot.

## Escopo e limitações

Este projeto é voltado para operadores que já entendem Proxmox, Virtualizor, comportamento do monitor do QEMU e as implicações de segurança de lidar com senhas VNC.

Ele não:

- substitui a lógica de provisionamento do Virtualizor
- criptografa ou abstrai as senhas VNC
- garante compatibilidade com qualquer build de Proxmox ou Virtualizor sem validação

## Licença

Este projeto usa a licença MIT. Vê [LICENSE](LICENSE).
