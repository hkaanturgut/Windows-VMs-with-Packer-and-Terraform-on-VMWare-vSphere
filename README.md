# Windows Server 2025 templates for multiple vCenters

Packer builds a Windows Server 2025 Datacenter template on each vCenter, reading credentials from Azure Blob Storage.
Deploying VMs from the template is handled in a separate Terraform repository.

Forked from [hkaanturgut's project](https://github.com/hkaanturgut/Windows-VMs-with-Packer-and-Terraform-on-VMWare-vSphere).

## Layout

| Path | Purpose |
|---|---|
| `vcenters/<name>.json` | Settings for one vCenter |
| `azure.json` | Storage account and container that hold the secrets |
| `scripts/Build-Template.ps1` | Builds on one vCenter or `all` |
| `packer-vsphere/windows/` | Packer template, answer file and Windows setup scripts |

## Requirements

- Packer and the Azure CLI
- Network access from the machine running the build to vCenter and ESXi (443) and to the new VM (WinRM, 5985)
- DHCP on the build network
- The Windows Server 2025 ISO on a datastore in each vCenter

## Setup

1. **Azure:** put your storage account and private secrets container in `azure.json`. Whoever runs the build needs the
   *Storage Blob Data Reader* role on that container.
2. **Settings:** copy `vcenters/example.json` to `vcenters/<name>.json` for each vCenter. `all` ignores `example.json`.
3. **Secrets:** upload one blob per vCenter to the container, named `<name>.json`. Never commit it.

   ```json
   {
     "vsphere_user": "",
     "vsphere_password": "",
     "windows_admin_password": "",
     "windows_product_key": ""
   }
   ```

   The product key is optional. The Administrator password must meet Windows complexity rules.

## Use

```powershell
.\scripts\Build-Template.ps1 -VCenter vcenter01 -ValidateOnly
az login
.\scripts\Build-Template.ps1 -VCenter vcenter01
.\scripts\Build-Template.ps1 -VCenter all
```

A build stops if the template already exists. Add `-ReplaceTemplate` to delete and rebuild it.

## Settings that vary by vCenter

- **`guest_os_type`:** `windows2022srvNext_64Guest` is Windows Server 2025 and needs a recent ESXi 8 host. On older
  hosts use `windows2019srvNext_64Guest` (Windows Server 2022), and check that VMware supports it for your version.
- **`windows_image_name`:** must match the ISO. List the names with `Get-WindowsImage -ImagePath D:\sources\install.wim`.
  Use `Windows Server 2025 SERVERDATACENTERCORE` for Server Core.
- **`tools_iso_path`:** set this if the host has no built-in VMware Tools ISO.
- **`template_cpus`, `template_memory_mb`, `template_disk_gb`:** default to 2, 4096 and 60.

## Using the template from Terraform

- The template uses EFI firmware with Secure Boot and a PVSCSI disk controller. Clones must match, or Windows may not boot.
- The template is not generalized. Use a `customize` block with `windows_options`, which runs Sysprep on each clone.

## GitHub Actions

The workflow is started by hand and needs a self-hosted Windows runner with the tools above. Set the repository variables
`AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID`, and add a federated credential for this repository in Azure.

**Do not attach a self-hosted runner to a public repository.** Pull requests from strangers may be able to run code on it.
Use a private copy.

## License

See [LICENSE](LICENSE).
