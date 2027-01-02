Name:           opensuse-kernel-hibernate-sb
Version:        1.1
Release:        0
Summary:        Kernel that can hibernate with Secure Boot on, with setup
License:        GPL-2.0-only
URL:            https://github.com/vj-unix/linux-hibernate-secureboot
Source0:        hibernate-kernel-setup
BuildArch:      noarch
Requires:       kernel-hibernate
Requires:       mokutil

%description
Installs the patched kernel and adds lockdown_hibernate to the kernel
command line. Unofficial, and it relaxes kernel lockdown.

%prep

%build

%install
install -Dm755 %{SOURCE0} %{buildroot}%{_sbindir}/hibernate-kernel-setup

%posttrans
%{_sbindir}/hibernate-kernel-setup || echo "Run: sudo hibernate-kernel-setup"

%preun
if [ "$1" = 0 ]; then
    %{_sbindir}/hibernate-kernel-setup --remove || :
fi

%files
%{_sbindir}/hibernate-kernel-setup

%changelog
