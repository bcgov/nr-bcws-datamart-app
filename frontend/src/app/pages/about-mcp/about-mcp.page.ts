import { ChangeDetectionStrategy, Component, inject } from '@angular/core';
import { DataMartMarkdownComponent } from '../../components/datamart-markdown/datamart-markdown.component';
import { ApplicationStateService } from '../../services/application-state.service';

@Component( {
    selector: 'about-mcp-page',
    templateUrl: './about-mcp.page.html',
    styleUrl: './about-mcp.page.scss',
    changeDetection: ChangeDetectionStrategy.Eager,
    imports: [
        DataMartMarkdownComponent,
    ]
} )
export class AboutMcpPage {
    applicationStateService = inject( ApplicationStateService )

    readonly mcpBaseUrl = new URL( this.applicationStateService.environment.MCP_BASE_URL, document.baseURI ).href.replace( /\/$/, '' )
}
