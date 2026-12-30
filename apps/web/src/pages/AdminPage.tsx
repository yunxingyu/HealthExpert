/**
 * The data management page, reachable only through the guarded `/admin`
 * route: a heading and the user management table.
 */

import type {MembershipLevel} from '../types.js';
import {UserManagementPage} from './UserManagementPage.js';

export function AdminPage({levels}: {levels: MembershipLevel[]}) {
  return (
    <div className="he-admin">
      <div className="he-admin-inner">
        <header className="he-admin-head">
          <span className="he-admin-eyebrow">管理后台</span>
          <h1>数据管理</h1>
          <p>管理用户账号、角色与会员等级，为保健中心高级功能配置会员权限。</p>
        </header>
        <UserManagementPage levels={levels} />
      </div>
    </div>
  );
}
