# locals {
#   config_path = "/etc/registry"
#   build_path = "/build"

#   manifests = concat([
#     for _, m in [
#       {
#         apiVersion = "batch/v1"
#         kind       = "CronJob"
#         metadata = {
#           name = var.name
#           labels = {
#             app     = var.name
#             release = var.release
#           }
#         }
#         spec = {
#           schedule          = "0 * * * *"
#           suspend           = false
#           concurrencyPolicy = "Forbid"
#           jobTemplate = {
#             spec = {
#               ttlSecondsAfterFinished = 1800
#               template = {
#                 spec = {
#                   restartPolicy = "Never"
#                   initContainers = [
#                     {
#                       name  = "keepalived-build"
#                       image = var.images.fedora
#                       args = [
#                         "bash",
#                         "-c",
#                         <<-EOF
#                         dnf install -y --setopt=install_weak_deps=False \
#                           rpmdevtools \
#                           dnf-plugins-core \
#                           libnftnl-devel \
#                           unzip

#                         mkdir -p $HOME/rpmbuild
#                         cd $HOME/rpmbuild

#                         source /etc/os-release
#                         git clone --depth 1 -b f$VERSION_ID \
#                           https://src.fedoraproject.org/rpms/keepalived.git SOURCES/
#                         cd SOURCES
#                         spectool -gR keepalived.spec
#                         dnf builddep -y keepalived.spec
#                         rpmbuild -bb keepalived.spec \
#                           --without snmp \
#                           --with nftables \
#                           --without debug

#                         cp -r $HOME/rpmbuild/RPMS/$(arch)/. ${local.build}/
#                         EOF
#                       ]
#                       volumeMounts = [
#                         {
#                           name      = "build"
#                           mountPath = local.build_path
#                         },
#                       ]
#                     },
#                     {
#                       name  = "cosa-build"
#                       image = var.images.cosa
#                       args = [
#                         "bash",
#                         "-c",
#                         <<-EOF
#                         cd /srv

#                         git clone --depth=1 --shallow-submodules --recurse-submodules \
#                           ${{ github.server_url }}/${{ github.repository }}.git repo

#                         cd repo/fedora-coreos-config
#                         cp -r ../overlay/. .

#                         mkdir -p overlay.d/91custom/etc/pki/ca-trust/source/anchors
#                         echo -e "$INTERNAL_CA_CERT" > overlay.d/91custom/etc/pki/ca-trust/source/anchors/ca.crt

#                         cd /srv/workspace
#                         cp  -r ${local.build}/ overrides/rpm/

#                         cosa init --force /srv/repo/fedora-coreos-config
#                         cosa build --version=$BUILD_TAG
#                         cosa buildextend-live

#                         sudo coreos-installer iso kargs modify --append \
#                           $BUILD_TAG_KARG=$BUILD_TAG \
#                           /srv/builds/latest/$(arch)/fedora-*-live-*.iso
#                         EOF
#                       ]
#                       volumeMounts = [
#                         {
#                           name      = "build"
#                           mountPath = local.build_path
#                         },
#                       ]
#                     },
#                   ]
#                   containers = [
#                     {
#                       name  = var.name
#                       image = var.images.registry
#                       args = [
#                         "garbage-collect",
#                         "--delete-untagged",
#                         "${local.config_path}/config.yaml",
#                       ]
#                       env = [
#                         {
#                           name = "REGISTRY_STORAGE_S3_ACCESSKEY"
#                           valueFrom = {
#                             secretKeyRef = {
#                               name = var.minio_access_secret
#                               key  = "AWS_ACCESS_KEY_ID"
#                             }
#                           }
#                         },
#                         {
#                           name = "REGISTRY_STORAGE_S3_SECRETKEY"
#                           valueFrom = {
#                             secretKeyRef = {
#                               name = var.minio_access_secret
#                               key  = "AWS_SECRET_ACCESS_KEY"
#                             }
#                           }
#                         },
#                       ]
#                       volumeMounts = [
#                         {
#                           name      = "build"
#                           mountPath = local.build_path
#                         },
#                         {
#                           name      = "ca-trust-bundle"
#                           mountPath = "/etc/ssl/certs/ca-certificates.crt"
#                           readOnly  = true
#                         },
#                       ]
#                     },
#                   ]
#                   volumes = [
#                     {
#                       name = "build"
#                       emptyDir = {

#                       }
#                     },
#                     {
#                       name = "ca-trust-bundle"
#                       hostPath = {
#                         path = "/etc/ssl/certs/ca-certificates.crt"
#                         type = "File"
#                       }
#                     },
#                   ]
#                   dnsConfig = {
#                     options = [
#                       {
#                         name  = "ndots"
#                         value = "2"
#                       },
#                     ]
#                   }
#                 }
#               }
#             }
#           }
#         }
#       },
#     ] :
#     yamlencode(m)
#     ], [
#     module.secret.manifest,
#     module.deployment.manifest,
#     module.tls.manifest,
#     module.service.manifest,
#   ])
# }