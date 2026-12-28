packer {
  required_plugins {
    vsphere = {
      source  = "github.com/vmware/vsphere"
      version = ">= 2.5.1, < 3.0.0"
    }
  }
}

# ---- Secrets: supplied as PKR_VAR_* by scripts/Build-Template.ps1 ----
variable "vsphere_user" {
  type      = string
  sensitive = true
}
variable "vsphere_password" {
  type      = string
  sensitive = true
}
variable "windows_admin_password" {
  type      = string
  sensitive = true
}
variable "windows_product_key" {
  type        = string
  default     = ""
  sensitive   = true
  description = "Optional. Leave empty for evaluation media."
}

# ---- Per-vCenter settings: vcenters/<name>.json ----
variable "vsphere_server" { type = string }
variable "vsphere_allow_unverified_ssl" {
  type    = bool
  default = false
}
variable "datacenter" { type = string }
variable "cluster" { type = string }
variable "datastore" { type = string }
variable "network" { type = string }
variable "template_folder" { type = string }
variable "template_name" { type = string }
variable "iso_path" { type = string }
variable "tools_iso_path" {
  type    = string
  default = "[] /vmimages/tools-isoimages/windows.iso"
}
variable "guest_os_type" {
  type    = string
  default = "windows2022srvNext_64Guest"
}
variable "firmware" {
  type    = string
  default = "efi-secure"
  validation {
    condition     = contains(["efi", "efi-secure"], var.firmware)
    error_message = "The answer file uses a GPT disk layout, so firmware must be efi or efi-secure."
  }
}
variable "windows_image_name" {
  type    = string
  default = "Windows Server 2025 SERVERDATACENTER"
}
variable "windows_time_zone" {
  type    = string
  default = "UTC"
}
variable "template_cpus" {
  type    = number
  default = 2
}
variable "template_memory_mb" {
  type    = number
  default = 4096
}
variable "template_disk_gb" {
  type    = number
  default = 60
}

locals {
  # Escape XML special characters so any password is safe in the answer file.
  admin_password_xml = replace(replace(replace(var.windows_admin_password, "&", "&amp;"), "<", "&lt;"), ">", "&gt;")
}

source "vsphere-iso" "windows2025" {
  vcenter_server      = var.vsphere_server
  username            = var.vsphere_user
  password            = var.vsphere_password
  insecure_connection = var.vsphere_allow_unverified_ssl

  datacenter = var.datacenter
  cluster    = var.cluster
  datastore  = var.datastore
  folder     = var.template_folder

  vm_name              = var.template_name
  guest_os_type        = var.guest_os_type
  firmware             = var.firmware
  CPUs                 = var.template_cpus
  RAM                  = var.template_memory_mb
  disk_controller_type = ["pvscsi"]
  storage {
    disk_size             = var.template_disk_gb * 1024
    disk_thin_provisioned = true
  }
  network_adapters {
    network      = var.network
    network_card = "vmxnet3"
  }

  # The VMware Tools ISO also supplies the PVSCSI driver to Windows Setup.
  cdrom_type = "sata"
  iso_paths  = [var.iso_path, var.tools_iso_path]
  floppy_content = {
    "autounattend.xml" = templatefile("${path.root}/autounattend.pkrtpl.hcl", {
      admin_password = local.admin_password_xml
      image_name     = var.windows_image_name
      product_key    = var.windows_product_key
      time_zone      = var.windows_time_zone
    })
  }
  floppy_files = [
    "${path.root}/scripts/disable-network-discovery.cmd",
    "${path.root}/scripts/disable-server-manager.ps1",
    "${path.root}/scripts/enable-rdp.cmd",
    "${path.root}/scripts/enable-winrm.ps1",
    "${path.root}/scripts/install-vm-tools.cmd",
    "${path.root}/scripts/set-temp.ps1",
  ]

  # EFI firmware shows "Press any key to boot from CD or DVD".
  boot_wait    = "3s"
  boot_command = ["<spacebar><wait1><spacebar><wait1><spacebar><wait1><spacebar>"]

  communicator   = "winrm"
  winrm_username = "Administrator"
  winrm_password = var.windows_admin_password
  winrm_timeout  = "1h30m"

  shutdown_command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\\Windows\\Temp\\finalize.ps1"
  shutdown_timeout = "15m"

  remove_cdrom        = true
  convert_to_template = true
}

build {
  sources = ["source.vsphere-iso.windows2025"]

  # Fail the build if the wrong edition was installed.
  provisioner "powershell" {
    inline = [
      "$ErrorActionPreference = 'Stop'",
      "$os = Get-CimInstance Win32_OperatingSystem",
      "Write-Output $os.Caption",
      "if ($os.Caption -notmatch '2025 Datacenter') { throw \"Expected Windows Server 2025 Datacenter, got $($os.Caption)\" }",
    ]
  }

  provisioner "powershell" {
    script = "${path.root}/scripts/remove-build-secrets.ps1"
  }

  provisioner "file" {
    source      = "${path.root}/scripts/finalize.ps1"
    destination = "C:\\Windows\\Temp\\finalize.ps1"
  }
}
