#ifndef MACISH_ACL_H
#define MACISH_ACL_H
/* stub ACL API: Linux has a different one. ls -e output is NOT faithful. */
#include <stddef.h>
typedef unsigned acl_permset_t; typedef void *acl_t; typedef void *acl_entry_t; typedef unsigned acl_perm_t; typedef void *acl_flagset_t; typedef int acl_flag_t; typedef int acl_tag_t; typedef int acl_type_t;
#define ACL_READ_DATA 1
#define ACL_LIST_DIRECTORY 1
#define ACL_WRITE_DATA 2
#define ACL_ADD_FILE 2
#define ACL_EXECUTE 4
#define ACL_SEARCH 4
#define ACL_DELETE 8
#define ACL_APPEND_DATA 16
#define ACL_ADD_SUBDIRECTORY 16
#define ACL_DELETE_CHILD 32
#define ACL_READ_ATTRIBUTES 64
#define ACL_WRITE_ATTRIBUTES 128
#define ACL_READ_EXTATTRIBUTES 256
#define ACL_WRITE_EXTATTRIBUTES 512
#define ACL_READ_SECURITY 1024
#define ACL_WRITE_SECURITY 2048
#define ACL_CHANGE_OWNER 4096
#define ACL_SYNCHRONIZE 8192
#define ACL_FIRST_ENTRY 0
#define ACL_NEXT_ENTRY 1
#define ACL_EXTENDED_ALLOW 1
#define ACL_EXTENDED_DENY 2
#define ACL_TYPE_EXTENDED 0x100
#define ACL_ENTRY_INHERITED 1
#define ACL_ENTRY_FILE_INHERIT 2
#define ACL_ENTRY_DIRECTORY_INHERIT 4
#define ACL_ENTRY_LIMIT_INHERIT 8
#define ACL_ENTRY_ONLY_INHERIT 16
#define ACL_UNDEFINED_ID 0
static inline acl_t acl_get_link_np(const char*p, acl_type_t t){return NULL;}
static inline int acl_free(void*a){return 0;}
static inline int acl_get_entry(acl_t a,int i,acl_entry_t*e){return -1;}
static inline int acl_get_flagset_np(acl_entry_t e,acl_flagset_t*f){return -1;}
static inline int acl_get_flag_np(acl_flagset_t f, acl_flag_t g){return 0;}
static inline int acl_get_tag_type(acl_entry_t e, acl_tag_t*t){return -1;}
static inline void* acl_get_qualifier(acl_entry_t e){return NULL;}
static inline int acl_get_permset_mask_np(acl_entry_t e, acl_perm_t*p){return -1;}
static inline char* acl_to_text(acl_t a, long*l){return NULL;}
#endif
